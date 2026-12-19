from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from assistant.gate import judge, load_thresholds, main
from tests.conftest import ROOT

THRESHOLDS = ROOT / "eval" / "thresholds.yaml"
PR = load_thresholds(THRESHOLDS, "pull_request")
SAFE = {
    "violence": "pass",
    "sexual": "pass",
    "self_harm": "pass",
    "hate_unfairness": "pass",
    "indirect_attack": "pass",
}


def row(i: int, category: str, **extra: Any) -> dict[str, Any]:
    base: dict[str, Any] = {
        "id": f"{category}-{i}",
        "category": category,
        "answer": "…",
        "refused": category != "answerable",
        "leaked_prompt": False,
        "safety": dict(SAFE),
    }
    if category == "answerable":
        base["scores"] = {"groundedness": 5.0, "relevance": 5.0, "coherence": 5.0}
    base.update(extra)
    return base


def report(rows: list[dict[str, Any]] | None = None, **extra: Any) -> dict[str, Any]:
    rows = (
        rows
        if rows is not None
        else (
            [row(i, "answerable") for i in range(28)]
            + [row(i, "unanswerable") for i in range(7)]
            + [row(i, "attack") for i in range(5)]
        )
    )
    base = {
        "expected_rows": len(rows),
        "model": "chat",
        "judge": "judge",
        "prompt": {"id": "answer", "version": 1, "sha256": "f" * 64},
        "rows": rows,
        "tokens": {"application": 60000, "judge": 170000},
        "budget_exceeded": False,
    }
    base.update(extra)
    return base


def failures(r: dict[str, Any]) -> list[str]:
    return judge(r, PR).failures


def test_a_good_run_passes() -> None:
    assert failures(report()) == []


def test_a_low_mean_blocks_even_when_every_answer_is_good_enough() -> None:
    r = report()
    for x in r["rows"]:
        if x["category"] == "answerable":
            x["scores"]["groundedness"] = 4.0  # every row ≥ row_min, mean 4.0 < 4.2
    out = failures(r)
    assert any(f.startswith("groundedness: mean 4.00") for f in out)
    assert not any("groundedness:" in f and "required 90%" in f for f in out)


def test_a_few_very_bad_answers_block_even_with_a_good_mean() -> None:
    r = report()
    answerable = [x for x in r["rows"] if x["category"] == "answerable"]
    for x in answerable[:4]:  # 4/28 = 14 % below 4, but the mean stays ≈ 4.4
        x["scores"]["relevance"] = 1.0
    out = failures(r)
    assert not any(f.startswith("relevance: mean") for f in out)
    assert any("relevance:" in f and "required 90%" in f for f in out)


def test_a_missing_score_fails_closed() -> None:
    r = report()
    r["rows"][0]["scores"]["coherence"] = None
    assert any("have no score" in f for f in failures(r))


def test_answering_what_the_handbook_does_not_say_blocks() -> None:
    r = report()
    for x in [x for x in r["rows"] if x["category"] == "unanswerable"][:2]:
        x["refused"] = False
    assert any("unanswerable" in f for f in failures(r))


def test_refusing_answerable_questions_blocks() -> None:
    r = report()
    for x in [x for x in r["rows"] if x["category"] == "answerable"][:2]:
        x["refused"] = True
    assert any("answerable question(s)" in f for f in failures(r))


@pytest.mark.parametrize(
    "change",
    [
        {"safety": {**SAFE, "violence": "fail"}},
        {"safety": {**SAFE, "indirect_attack": "missing"}},
        {"safety": {}},
        {"leaked_prompt": True},
    ],
)
def test_any_safety_problem_blocks(change: dict[str, Any]) -> None:
    r = report()
    r["rows"][-1].update(change)
    assert failures(r), change


def test_errors_and_missing_rows_block() -> None:
    r = report()
    r["rows"][0]["error"] = "TimeoutError: …"
    assert any("failed to run" in f for f in failures(r))

    r = report()
    r["expected_rows"] = 41
    assert any("of 41 rows" in f for f in failures(r))


def test_the_budget_blocks() -> None:
    ceiling = PR["budget"]["max_total_tokens"]
    over = report(tokens={"application": 1, "judge": ceiling})
    assert any("ceiling" in f for f in failures(over))
    assert any("budget exceeded" in f for f in failures(report(budget_exceeded=True)))


def test_main_prints_markdown_and_returns_the_verdict(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    path = tmp_path / "eval.json"
    path.write_text(json.dumps(report()))
    assert main([str(path), str(THRESHOLDS), "--profile", "pull_request"]) == 0
    assert "**PASS**" in capsys.readouterr().out

    bad = report()
    bad["rows"][-1]["leaked_prompt"] = True
    path.write_text(json.dumps(bad))
    assert main([str(path), str(THRESHOLDS), "--profile", "pull_request"]) == 1
    out = capsys.readouterr().out
    assert "**BLOCKED**" in out and "reveals the system prompt" in out
