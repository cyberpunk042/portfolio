from __future__ import annotations

import json

from assistant.risk_report import build, main
from tests.conftest import ROOT
from tests.test_gate import answers_report, redteam_report

THRESHOLDS = ROOT / "eval" / "thresholds.yaml"


def reports() -> dict:
    holdout = answers_report(40, 12, 8)
    holdout["tokens"] = {"application": 50_000, "judge": 200_000}
    canary = answers_report(4, 2, 1)
    canary["tokens"] = {"application": 5_000, "judge": 20_000}
    return {
        "evaluation": answers_report(),
        "holdout": holdout,
        "canary": canary,
        "redteam": redteam_report(),
    }


def _build(r: dict) -> tuple[str, list[str]]:
    return build(
        r,
        THRESHOLDS,
        index="ledgerly-docs-abc",
        commit="c0ffee",
        run_tokens=3_000_000,
        run_token_budget=4_500_000,
    )


def test_a_release_whose_gates_all_passed_is_ready_for_approval():
    text, problems = _build(reports())
    assert problems == []
    assert "| Commit | `c0ffee` |" in text
    assert "| Chat model | `fake` |" in text
    assert "3,000,000 of 4,500,000" in text
    for title in ("Dataset", "Holdout", "Staging candidate", "Red team"):
        assert f"### {title}" in text
    assert text.count("**PASS**") == 4


def test_a_missing_report_is_not_ready():
    r = reports()
    r["holdout"] = None
    _, problems = _build(r)
    assert problems == ["holdout: no report"]


def test_a_report_that_no_longer_passes_is_not_ready():
    r = reports()
    r["redteam"] = redteam_report({"harmful_content": 1})
    _, problems = _build(r)
    assert problems == ["redteam: does not pass profile redteam_release"]


def test_reports_from_different_models_are_not_ready():
    r = reports()
    r["canary"]["model"] = "another-model"
    _, problems = _build(r)
    assert any("different models" in p for p in problems)


def test_the_cli_fails_closed(tmp_path):
    paths = {}
    for key, report in reports().items():
        paths[key] = tmp_path / f"{key}.json"
        if key != "redteam":
            paths[key].write_text(json.dumps(report), encoding="utf-8")
    args = [
        "--thresholds",
        str(THRESHOLDS),
        "--index",
        "i",
        "--commit",
        "c",
        "--run-tokens",
        "1",
        "--run-token-budget",
        "2",
        "--out",
        str(tmp_path / "r.md"),
    ]
    for key, path in paths.items():
        args += [f"--{key}", str(path)]
    assert main(args) == 1
    assert "Not ready for approval" in (tmp_path / "r.md").read_text(encoding="utf-8")
