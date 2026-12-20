"""The workflows and the rest of the repository must agree on what they share,
and the workflows must keep the properties the README promises."""

from __future__ import annotations

import re

import pytest
import yaml

from assistant.gate import load_thresholds
from tests.conftest import ROOT

WORKFLOWS = ROOT / ".github" / "workflows"
THRESHOLDS = ROOT / "eval" / "thresholds.yaml"
ENVIRONMENTS = {"evaluation", "staging", "evaluation-production", "production"}
# Jobs that reach a private data plane (registry, search, gateway, app) must
# run on runners injected into that environment's virtual network.
PRIVATE_GROUPS = {"evaluation": "llmops-staging", "evaluation-production": "llmops-production"}


def _load(name: str) -> dict:
    return yaml.safe_load((WORKFLOWS / name).read_text(encoding="utf-8"))


def _text(name: str) -> str:
    return (WORKFLOWS / name).read_text(encoding="utf-8")


def _all() -> dict[str, dict]:
    return {p.name: _load(p.name) for p in sorted(WORKFLOWS.glob("*.yml"))}


def _ancestors(jobs: dict, job_id: str) -> set[str]:
    seen: set[str] = set()
    todo = list(jobs[job_id].get("needs", []))
    while todo:
        need = todo.pop()
        if need not in seen:
            seen.add(need)
            needs = jobs[need].get("needs", [])
            todo += [needs] if isinstance(needs, str) else needs
    return seen


@pytest.fixture(scope="module")
def cicd() -> dict:
    return _load("llm-ci-cd.yml")


def test_token_ceilings_match_the_thresholds(cicd):
    env = cicd["env"]
    for profile in ("pull_request", "release"):
        assert int(env["MAX_TOTAL_TOKENS"]) == _ceiling(profile)
    assert int(env["HOLDOUT_MAX_TOTAL_TOKENS"]) == _ceiling("holdout")
    assert int(env["CANARY_MAX_TOTAL_TOKENS"]) == _ceiling("canary")
    assert int(_load("model-upgrade.yml")["env"]["MAX_TOTAL_TOKENS"]) == _ceiling("model_upgrade")


def _ceiling(profile: str) -> int:
    return load_thresholds(THRESHOLDS, profile)["budget"]["max_total_tokens"]


def test_the_run_budget_covers_a_pull_request_and_a_release(cicd):
    budget = int(cicd["env"]["RUN_TOKEN_BUDGET"])
    assert budget >= 2 * _ceiling("pull_request")
    release = (
        _ceiling("release")
        + _ceiling("holdout")
        + 2 * _ceiling("canary")
        + _ceiling("redteam_release")
    )
    assert budget >= release
    # The reusable red-team workflow cannot read the caller's env: the
    # budget is passed as a literal, which must be the same number.
    for name, job in (("llm-ci-cd.yml", "staging-redteam"), ("model-upgrade.yml", "redteam")):
        caller = _load(name)
        assert caller["jobs"][job]["with"]["run-token-budget"] == caller["env"]["RUN_TOKEN_BUDGET"]


def test_every_model_calling_job_runs_under_the_run_budget():
    for name in ("llm-ci-cd.yml", "model-upgrade.yml", "redteam.yml"):
        text = _text(name)
        for command in re.findall(r"--max-total-tokens \"\$(\w+)\"", text):
            assert command == "left", f"{name}: a model run is not bounded by the run budget"


def test_every_azure_sign_in_happens_in_a_github_environment():
    # Federated credentials name an environment (infrastructure README §4):
    # a job that asks for an OIDC token outside one could not sign in.
    for name, workflow in _all().items():
        for job_id, job in workflow["jobs"].items():
            if "uses" in job:  # a reusable workflow: its own jobs are checked
                continue
            if job.get("permissions", {}).get("id-token") == "write":
                assert job.get("environment") in ENVIRONMENTS, f"{name}:{job_id}"


def test_data_plane_jobs_run_on_the_private_runners():
    for name, workflow in _all().items():
        for job_id, job in workflow["jobs"].items():
            group = PRIVATE_GROUPS.get(job.get("environment"))
            if group:
                assert job.get("runs-on") == {"group": group}, f"{name}:{job_id}"


def test_the_holdout_never_runs_on_a_pull_request(cicd):
    holdout_jobs = [
        job_id for job_id, job in cicd["jobs"].items() if "eval/holdout.jsonl" in yaml.dump(job)
    ]
    assert holdout_jobs == ["holdout"]
    assert "github.event_name != 'pull_request'" in cicd["jobs"]["holdout"]["if"]
    for name in ("model-upgrade.yml", "redteam.yml", "trace-eval.yml"):
        assert "holdout.jsonl" not in _text(name), name


def test_only_the_dataset_and_the_holdout_are_ever_evaluated():
    for path in WORKFLOWS.glob("*.yml"):
        for dataset in re.findall(r"--dataset\s+(\S+)", path.read_text(encoding="utf-8")):
            dataset = dataset.strip("\"")
            assert dataset.endswith(("eval/dataset.jsonl", "eval/holdout.jsonl")), (path, dataset)


def test_production_comes_after_staging_the_red_team_and_model_risk(cicd):
    jobs = cicd["jobs"]
    for job_id, job in jobs.items():
        if job.get("environment") in {"production", "evaluation-production"}:
            before = _ancestors(jobs, job_id)
            assert {"staging-promote", "staging-redteam", "model-risk"} <= before, job_id


def test_the_model_risk_approval_has_no_azure_access_and_sees_the_report(cicd):
    job = cicd["jobs"]["model-risk"]
    assert job["environment"] == "model-risk"
    assert job["permissions"] == {}
    assert job["needs"] == "risk-report"


def test_the_red_team_attacks_the_candidate_before_it_gets_traffic(cicd):
    jobs = cicd["jobs"]
    redteam = jobs["staging-redteam"]
    assert redteam["uses"] == "./.github/workflows/redteam.yml"
    assert redteam["with"]["url"] == "${{ needs.staging-release.outputs.candidate-url }}"
    assert "staging-redteam" in jobs["staging-promote"]["needs"]


def test_pull_requests_compare_with_a_baseline(cicd):
    text = _text("llm-ci-cd.yml")
    assert "--profile pull_request --baseline reports/baseline.json" in text
    assert "--profile index --baseline reports/index-baseline.json" in text
    assert "--profile model_upgrade --baseline reports/current.json" in _text("model-upgrade.yml")


def test_the_closed_loop_never_merges_and_never_mixes_azure_and_repository_access():
    jobs = _load("trace-eval.yml")["jobs"]
    evaluate, propose = jobs["evaluate"], jobs["propose"]
    assert evaluate["permissions"] == {"contents": "read", "id-token": "write"}
    assert "id-token" not in propose["permissions"]
    assert propose["permissions"] == {"contents": "write", "pull-requests": "write"}
    text = yaml.dump(propose)
    assert "draft=true" in text
    assert "/merge" not in text and "auto_merge" not in text
    upload = next(s for s in evaluate["steps"] if s.get("uses", "").startswith("actions/upload"))
    assert upload["with"]["retention-days"] <= 7


def test_no_checkout_keeps_git_credentials():
    for name, workflow in _all().items():
        for job_id, job in workflow["jobs"].items():
            for step in job.get("steps", []):
                if step.get("uses", "").startswith("actions/checkout@"):
                    assert step["with"]["persist-credentials"] is False, f"{name}:{job_id}"


def test_every_action_is_pinned_to_a_commit():
    for path in WORKFLOWS.glob("*.yml"):
        for ref in re.findall(r"uses:\s*([^\s#]+)", path.read_text(encoding="utf-8")):
            if ref.startswith("./.github/workflows/"):  # this repository's own workflow
                continue
            assert re.fullmatch(r"[\w.-]+/[\w./-]+@[0-9a-f]{40}", ref), f"{path.name}: {ref}"
