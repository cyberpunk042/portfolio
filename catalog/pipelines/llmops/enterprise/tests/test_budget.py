from __future__ import annotations

import json

import pytest

from assistant.budget import BudgetError, main, remaining, report_tokens, spent


def test_a_report_counts_every_kind_of_token():
    assert report_tokens({"tokens": {"application": 10, "embedding": 2, "judge": 5}}) == 17


@pytest.mark.parametrize(
    "tokens", [None, {}, {"judge": -1}, {"judge": "12"}, {"judge": True}, {"judge": 1.5}]
)
def test_a_report_without_trustworthy_counts_is_refused(tokens):
    with pytest.raises(BudgetError):
        report_tokens({"tokens": tokens})


def test_the_running_total_adds_this_jobs_reports_to_what_came_before():
    reports = [{"tokens": {"judge": 100}}, {"tokens": {"application": 50, "scorer": 25}}]
    assert spent(reports, before=1000) == 1175


def test_the_next_job_gets_what_is_left_capped_by_its_own_ceiling():
    assert remaining(5_000_000, 1_000_000) == 4_000_000
    assert remaining(5_000_000, 1_000_000, cap=450_000) == 450_000
    assert remaining(5_000_000, 4_900_000, cap=450_000) == 100_000
    assert remaining(5_000_000, 5_200_000) <= 0


def test_the_cli_stops_a_job_when_the_run_budget_is_spent(capsys):
    assert main(["remaining", "--budget", "100", "--spent", "100"]) == 1
    assert "exhausted" in capsys.readouterr().err
    assert main(["remaining", "--budget", "100", "--spent", "40", "--cap", "50"]) == 0
    assert capsys.readouterr().out.strip() == "50"


def test_the_cli_prints_the_new_running_total(tmp_path, capsys):
    report = tmp_path / "r.json"
    report.write_text(json.dumps({"tokens": {"judge": 7, "application": 3}}), encoding="utf-8")
    assert main(["spent", str(report), "--before", "90"]) == 0
    assert capsys.readouterr().out.strip() == "100"


def test_the_cli_prints_a_profiles_own_ceiling(capsys):
    from tests.conftest import ROOT

    assert (
        main(["ceiling", str(ROOT / "eval" / "thresholds.yaml"), "--profile", "redteam_release"])
        == 0
    )
    assert capsys.readouterr().out.strip() == "450000"
