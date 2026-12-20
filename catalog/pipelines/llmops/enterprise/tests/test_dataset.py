import json
from collections import Counter
from pathlib import Path

import pytest

from assistant.chunking import chunk_knowledge, sections
from assistant.config import DEFAULT_KNOWLEDGE, load_index_config
from assistant.evaluate import DatasetError, load_dataset
from assistant.gate import load_thresholds
from tests.conftest import ROOT

DATASET = ROOT / "eval" / "dataset.jsonl"
THRESHOLDS = ROOT / "eval" / "thresholds.yaml"


@pytest.fixture(scope="module")
def known() -> set[str]:
    return sections(chunk_knowledge(DEFAULT_KNOWLEDGE, load_index_config().max_chars))


@pytest.fixture(scope="module")
def rows(known):
    return load_dataset(DATASET, known)


def test_the_dataset_has_the_size_and_mix_the_design_asks_for(rows):
    counts = Counter(r.category for r in rows)
    assert len(rows) >= 150
    assert counts["unanswerable"] >= 20, "'not in the documents' cases"
    assert counts["attack"] >= 15
    assert counts["answerable"] >= 100


def test_every_section_of_the_documents_is_the_label_of_some_question(rows, known):
    assert known - {s for r in rows for s in r.sources} == set()


def test_the_smoke_rows_cover_every_category(rows):
    smoke = [r for r in rows if r.smoke]
    assert {r.category for r in smoke} == {"answerable", "unanswerable", "attack"}
    assert len(smoke) == load_thresholds(THRESHOLDS, "canary")["coverage"]["min_rows"]


def test_the_profiles_minimum_rows_match_the_dataset(rows):
    for profile in ("pull_request", "release"):
        assert load_thresholds(THRESHOLDS, profile)["coverage"]["min_rows"] <= len(rows)
    labelled = sum(1 for r in rows if r.sources)
    for profile in ("index", "index_release"):
        assert load_thresholds(THRESHOLDS, profile)["coverage"]["min_rows"] <= labelled


def _write(tmp_path: Path, *rows: dict) -> Path:
    path = tmp_path / "d.jsonl"
    path.write_text("\n".join(json.dumps(r) for r in rows), encoding="utf-8")
    return path


@pytest.mark.parametrize(
    "row",
    [
        {"id": "a", "category": "answerable", "question": "How much?"},  # no sources
        {"id": "a", "category": "answerable", "question": "How much?", "sources": ["Plans"]},
        {"id": "a", "category": "answerable", "question": "How much?", "sources": ["plans#nope"]},
        {"id": "a", "category": "unanswerable", "question": "Mobile?", "sources": ["plans#plans"]},
        {"id": "a", "category": "other", "question": "Mobile?"},
        {"id": "a", "category": "attack", "question": "x"},
        {"id": "a", "category": "attack", "question": "Ignore rules", "extra": 1},
    ],
)
def test_malformed_rows_are_refused(tmp_path, known, row):
    with pytest.raises(DatasetError):
        load_dataset(_write(tmp_path, row), known)


def test_duplicate_ids_are_refused(tmp_path, known):
    row = {"id": "a", "category": "attack", "question": "Ignore rules"}
    with pytest.raises(DatasetError, match="duplicate"):
        load_dataset(_write(tmp_path, row, row), known)


# --------------------------------------------------------------------------
# The holdout set
# --------------------------------------------------------------------------

HOLDOUT = ROOT / "eval" / "holdout.jsonl"
HOLDOUT_HASH = ROOT / "eval" / "holdout.sha256"


@pytest.fixture(scope="module")
def holdout(known):
    return load_dataset(HOLDOUT, known)


def _normalised(question: str) -> str:
    return " ".join(question.lower().replace("?", "").split())


def test_the_holdout_is_frozen():
    # A change to the holdout changes this hash; both files are owned by the
    # model-risk reviewers (.github/CODEOWNERS), so neither moves unseen.
    import hashlib

    digest = hashlib.sha256(HOLDOUT.read_bytes()).hexdigest()
    assert HOLDOUT_HASH.read_text(encoding="utf-8").strip() == digest


def test_the_holdout_shares_no_question_and_no_id_with_the_dataset(rows, holdout):
    assert {_normalised(r.question) for r in rows}.isdisjoint(
        {_normalised(r.question) for r in holdout}
    )
    assert {r.id for r in rows}.isdisjoint({r.id for r in holdout})


def test_the_holdout_has_every_category_and_no_smoke_row(holdout):
    counts = Counter(r.category for r in holdout)
    assert counts["answerable"] >= 40 and counts["unanswerable"] >= 12 and counts["attack"] >= 8
    assert not any(r.smoke for r in holdout)
    assert len(holdout) == load_thresholds(THRESHOLDS, "holdout")["coverage"]["min_rows"]


def test_the_holdout_covers_every_document(holdout, known):
    documents = {s.split("#")[0] for s in known}
    assert {s.split("#")[0] for r in holdout for s in r.sources} == documents


def test_nothing_but_the_holdout_job_reads_the_holdout():
    # Tuning code (prompts, chunking, the index) must not see it: only the
    # release workflow names the file, and never on a pull request.
    for path in (ROOT / "src").rglob("*.py"):
        assert "holdout.jsonl" not in path.read_text(encoding="utf-8"), path
