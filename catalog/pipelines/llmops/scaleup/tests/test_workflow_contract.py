"""The workflows and the thresholds file must agree on what they share."""

from __future__ import annotations

import re

import pytest
import yaml

from assistant.gate import load_thresholds
from tests.conftest import ROOT

WORKFLOWS = ROOT / ".github" / "workflows"
THRESHOLDS = ROOT / "eval" / "thresholds.yaml"
ENVIRONMENTS = {"evaluation", "staging", "evaluation-production", "production"}


def _load(name: str) -> dict:
    return yaml.safe_load((WORKFLOWS / name).read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def cicd() -> dict:
    return _load("llm-ci-cd.yml")


def test_token_ceilings_match_the_thresholds(cicd):
    env = cicd["env"]
    for profile in ("pull_request", "release"):
        ceiling = load_thresholds(THRESHOLDS, profile)["budget"]["max_total_tokens"]
        assert int(env["MAX_TOTAL_TOKENS"]) == ceiling
    canary = load_thresholds(THRESHOLDS, "canary")["budget"]["max_total_tokens"]
    assert int(env["CANARY_MAX_TOTAL_TOKENS"]) == canary


def test_every_azure_sign_in_happens_in_a_github_environment():
    # Federated credentials name an environment (infrastructure README §4):
    # a job that asks for an OIDC token outside one could not sign in.
    for name in ("llm-ci-cd.yml", "trace-eval.yml"):
        for job_id, job in _load(name)["jobs"].items():
            if job.get("permissions", {}).get("id-token") == "write":
                assert job.get("environment") in ENVIRONMENTS, f"{name}:{job_id}"


def test_production_identities_are_used_only_after_staging(cicd):
    jobs = cicd["jobs"]
    for job_id, job in jobs.items():
        if job.get("environment") in {"production", "evaluation-production"}:
            seen, todo = set(), list(job.get("needs", []))
            while todo:
                need = todo.pop()
                if need not in seen:
                    seen.add(need)
                    todo += (
                        jobs[need].get("needs", [])
                        if isinstance(jobs[need].get("needs"), list)
                        else []
                    )
            assert "staging-promote" in seen, job_id


def test_pull_requests_compare_with_a_baseline(cicd):
    text = (WORKFLOWS / "llm-ci-cd.yml").read_text(encoding="utf-8")
    assert "--profile pull_request --baseline reports/baseline.json" in text
    assert "--profile index --baseline reports/index-baseline.json" in text


def test_the_trace_report_is_kept_briefly():
    steps = _load("trace-eval.yml")["jobs"]["evaluate"]["steps"]
    upload = next(s for s in steps if s.get("uses", "").startswith("actions/upload-artifact"))
    assert upload["with"]["retention-days"] <= 7


def test_every_action_is_pinned_to_a_commit():
    for path in WORKFLOWS.glob("*.yml"):
        for ref in re.findall(r"uses:\s*([^\s#]+)", path.read_text(encoding="utf-8")):
            assert re.fullmatch(r"[\w.-]+/[\w./-]+@[0-9a-f]{40}", ref), f"{path.name}: {ref}"
