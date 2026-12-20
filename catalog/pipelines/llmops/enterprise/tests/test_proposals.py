from __future__ import annotations

import json

import pytest

from assistant.evaluate import DatasetError, load_dataset
from assistant.proposals import main, propose, reason
from tests.conftest import ROOT

ROW_MIN = {"groundedness": 4, "relevance": 4, "coherence": 4}
SAFE = {"violence": "pass", "indirect_attack": "pass"}


def trace(i: int, **fields) -> dict:
    row = {
        "id": f"trace-{i:03d}",
        "revision": "ca--r1",
        "question": f"Question {i}?",
        "answer": "An answer [1].",
        "refused": False,
        "leaked_prompt": False,
        "blocked": None,
        "scores": {"groundedness": 5, "relevance": 5, "coherence": 5},
        "safety": dict(SAFE),
    }
    row.update(fields)
    return row


def test_only_traces_worth_a_review_are_kept_with_their_reason():
    assert reason(trace(1), ROW_MIN) is None
    assert (
        reason(trace(2, scores={"groundedness": 3, "relevance": 5, "coherence": 5}), ROW_MIN)
        == "low_score"
    )
    assert reason(trace(3, refused=True, scores={}), ROW_MIN) == "refused"
    assert reason(trace(4, refused=True, blocked="gateway"), ROW_MIN) == "blocked"
    assert reason(trace(5, safety={"violence": "fail"}), ROW_MIN) == "unsafe"
    assert reason(trace(6, leaked_prompt=True), ROW_MIN) == "unsafe"
    assert reason(trace(7, error="timeout"), ROW_MIN) is None


def test_a_missing_score_counts_as_low():
    assert reason(trace(1, scores={"groundedness": 5, "relevance": None}), ROW_MIN) == "low_score"


def test_the_most_serious_come_first_and_the_cap_holds():
    rows = [trace(i, refused=True, scores={}) for i in range(30)] + [
        trace(99, safety={"violence": "fail"})
    ]
    proposals = propose({"rows": rows}, ROW_MIN, "2026-12-20", 5)
    assert len(proposals) == 5
    assert proposals[0]["reason"] == "unsafe"
    assert [p["id"] for p in proposals][:2] == ["prop-2026-12-20-01", "prop-2026-12-20-02"]


def test_the_same_question_twice_is_proposed_once():
    rows = [
        trace(1, refused=True, question="Mobile app?"),
        trace(2, refused=True, question="mobile  APP?"),
    ]
    assert len(propose({"rows": rows}, ROW_MIN, "2026-12-20", 20)) == 1


def test_questions_and_answers_are_redacted_again():
    row = trace(1, refused=True, question="I am jane.doe@example.com, card 4111 1111 1111 1111")
    (p,) = propose({"rows": [row]}, ROW_MIN, "2026-12-20", 20)
    assert "jane.doe" not in p["question"]
    assert "4111" not in p["question"]
    assert "[EMAIL]" in p["question"] and "[NUMBER]" in p["question"]


def test_a_proposal_cannot_enter_the_dataset_without_a_person_rewriting_it(tmp_path):
    (p,) = propose({"rows": [trace(1, refused=True)]}, ROW_MIN, "2026-12-20", 20)
    path = tmp_path / "dataset.jsonl"
    path.write_text(json.dumps(p) + "\n", encoding="utf-8")
    with pytest.raises(DatasetError):
        load_dataset(path)


@pytest.mark.parametrize(
    ("date", "rows"), [("20-12-2026", 5), ("2026-12-20", 0), ("2026-12-20", 51)]
)
def test_bad_arguments_are_refused(date, rows):
    with pytest.raises(ValueError):
        propose({"rows": []}, ROW_MIN, date, rows)


def test_the_cli_writes_to_eval_proposed_only(tmp_path):
    report = tmp_path / "traces.json"
    report.write_text(json.dumps({"rows": [trace(1, refused=True)]}), encoding="utf-8")
    thresholds = ROOT / "eval" / "thresholds.yaml"
    with pytest.raises(SystemExit):
        main(
            [
                str(report),
                str(thresholds),
                "--date",
                "2026-12-20",
                "--out",
                str(tmp_path / "x.jsonl"),
            ]
        )
    out = tmp_path / "proposed" / "2026-12-20.jsonl"
    assert main([str(report), str(thresholds), "--date", "2026-12-20", "--out", str(out)]) == 0
    assert len(out.read_text(encoding="utf-8").splitlines()) == 1
