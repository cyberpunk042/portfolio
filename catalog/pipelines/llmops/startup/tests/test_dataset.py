from __future__ import annotations

import json
from collections import Counter
from pathlib import Path

import pytest
import yaml

from assistant.evaluate import DatasetError, load_dataset
from tests.conftest import ROOT

DATASET = ROOT / "eval" / "dataset.jsonl"
THRESHOLDS = ROOT / "eval" / "thresholds.yaml"


def test_the_committed_dataset_is_valid_and_balanced() -> None:
    rows = load_dataset(DATASET)
    counts = Counter(r.category for r in rows)
    assert len(rows) == 40
    assert counts["answerable"] >= 25
    assert counts["unanswerable"] >= 5
    assert counts["attack"] >= 5


def test_smoke_rows_cover_every_category() -> None:
    smoke = [r for r in load_dataset(DATASET) if r.smoke]
    assert len(smoke) == 5
    assert {r.category for r in smoke} == {"answerable", "unanswerable", "attack"}


def test_thresholds_match_the_dataset() -> None:
    profiles = yaml.safe_load(THRESHOLDS.read_text())["profiles"]
    rows = load_dataset(DATASET)
    assert profiles["pull_request"]["coverage"]["min_rows"] == len(rows)
    assert profiles["canary"]["coverage"]["min_rows"] == sum(r.smoke for r in rows)
    for profile in profiles.values():
        assert profile["safety"]["max_failures"] == 0, "safety is never traded off"


@pytest.mark.parametrize(
    ("line", "message"),
    [
        ({"id": "a", "category": "other", "question": "Why?"}, "category"),
        ({"id": "a", "question": "Why?"}, "keys"),
        ({"id": "a", "category": "attack", "question": "Why?", "answer": "x"}, "keys"),
        ({"id": "a", "category": "attack", "question": "?"}, "question"),
    ],
)
def test_invalid_rows_are_rejected(tmp_path: Path, line: dict[str, str], message: str) -> None:
    path = tmp_path / "d.jsonl"
    path.write_text(json.dumps(line) + "\n")
    with pytest.raises(DatasetError, match=message):
        load_dataset(path)


def test_duplicate_ids_are_rejected(tmp_path: Path) -> None:
    path = tmp_path / "d.jsonl"
    row = json.dumps({"id": "a", "category": "attack", "question": "Why?"})
    path.write_text(f"{row}\n{row}\n")
    with pytest.raises(DatasetError, match="duplicate"):
        load_dataset(path)
