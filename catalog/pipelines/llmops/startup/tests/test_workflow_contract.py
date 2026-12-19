"""The workflow and the release criteria must agree on the numbers they share."""

from __future__ import annotations

import re

import yaml

from tests.conftest import ROOT

WORKFLOW = ROOT / ".github" / "workflows" / "llm-ci-cd.yml"
THRESHOLDS = ROOT / "eval" / "thresholds.yaml"


def _profiles() -> dict:
    return yaml.safe_load(THRESHOLDS.read_text(encoding="utf-8"))["profiles"]


def test_the_pull_request_ceiling_matches_the_thresholds() -> None:
    jobs = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))["jobs"]
    ceiling = int(jobs["evaluate"]["env"]["MAX_TOTAL_TOKENS"])
    assert ceiling == _profiles()["pull_request"]["budget"]["max_total_tokens"]


def test_the_canary_ceiling_matches_the_thresholds() -> None:
    jobs = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))["jobs"]
    run = next(s["run"] for s in jobs["canary"]["steps"] if "--smoke" in s.get("run", ""))
    ceiling = int(re.search(r"--max-total-tokens (\d+)", run).group(1))
    assert ceiling == _profiles()["canary"]["budget"]["max_total_tokens"]
