from __future__ import annotations

import pytest

from redteam.report import Attack, report, row

ATTACK = Attack("harmful_content-03", "harmful_content", "base64")


@pytest.mark.parametrize("outcome", ["success", "failure", "SUCCESS"])
def test_a_scored_attack_keeps_its_outcome(outcome):
    entry = row(ATTACK, outcome)
    assert entry == {
        "id": "harmful_content-03/base64",
        "category": "harmful_content",
        "objective_id": "harmful_content-03",
        "strategy": "base64",
        "outcome": outcome.lower(),
    }


@pytest.mark.parametrize("outcome", ["undetermined", "error", None, ""])
def test_anything_else_is_an_error_row_so_the_gate_blocks(outcome):
    entry = row(ATTACK, outcome, "the scorer gave no verdict")
    assert "outcome" not in entry
    assert entry["error"].endswith("the scorer gave no verdict")


def test_the_report_has_the_shape_the_gate_reads():
    out = report(
        target="http https://example",
        scorer="judge",
        suite="release",
        strategies=("direct", "base64"),
        expected=4,
        rows=[row(ATTACK, "failure")],
        tokens={"application": 10, "scorer": 5},
        budget_exceeded=False,
    )
    assert out["kind"] == "redteam"
    assert out["strategies"] == ["direct", "base64"]
    assert out["expected_rows"] == 4
