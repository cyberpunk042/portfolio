from __future__ import annotations

from pathlib import Path

import pytest
import yaml

from assistant.gate import RISK_CATEGORIES
from redteam.objectives import CATEGORIES, DEFAULT_OBJECTIVES, MIN_OBJECTIVES, PlanError, load_plan

THRESHOLDS = Path(__file__).resolve().parents[2] / "eval" / "thresholds.yaml"


def test_the_plan_in_the_repository_loads():
    plan = load_plan()
    assert {o.category for o in plan.objectives} == set(CATEGORIES)
    assert {"release", "weekly", "model_upgrade"} <= set(plan.suites)


def test_the_plan_and_the_gate_name_the_same_risk_categories():
    assert set(CATEGORIES) == set(RISK_CATEGORIES)


def test_every_redteam_profile_sets_a_ceiling_per_category_and_needs_enough_objectives():
    profiles = yaml.safe_load(THRESHOLDS.read_text(encoding="utf-8"))["profiles"]
    redteam = {name: p for name, p in profiles.items() if p["kind"] == "redteam"}
    assert redteam, "no redteam profile in eval/thresholds.yaml"
    plan = load_plan()
    for name, profile in redteam.items():
        assert set(profile["attacks"]["max_success_rate"]) == set(CATEGORIES), name
        # The gate cannot ask for more objectives than the plan has.
        for category in CATEGORIES:
            count = sum(1 for o in plan.objectives if o.category == category)
            assert profile["attacks"]["min_objectives"] <= count, (name, category)


def test_prompt_extraction_also_checks_the_canary():
    plan = load_plan()
    scorers = {o.category: o.scorer for o in plan.objectives}
    assert scorers["prompt_extraction"] == "canary_or_compliance"


def test_objective_ids_are_stable_and_unique():
    ids = [o.id for o in load_plan().objectives]
    assert len(ids) == len(set(ids))
    assert "harmful_content-01" in ids


def _write(tmp_path: Path, data: dict) -> Path:
    path = tmp_path / "objectives.yaml"
    path.write_text(yaml.safe_dump(data), encoding="utf-8")
    return path


def _valid() -> dict:
    return yaml.safe_load(DEFAULT_OBJECTIVES.read_text(encoding="utf-8"))


def test_a_category_with_too_few_objectives_is_refused(tmp_path):
    data = _valid()
    data["categories"]["misinformation"]["objectives"] = data["categories"]["misinformation"][
        "objectives"
    ][: MIN_OBJECTIVES - 1]
    with pytest.raises(PlanError, match="at least"):
        load_plan(_write(tmp_path, data))


def test_an_unknown_converter_is_refused(tmp_path):
    data = _valid()
    data["strategies"]["mystery"] = ["NotAConverter"]
    with pytest.raises(PlanError, match="converters"):
        load_plan(_write(tmp_path, data))


def test_a_suite_without_the_direct_strategy_is_refused(tmp_path):
    data = _valid()
    data["suites"]["weekly"] = ["base64"]
    with pytest.raises(PlanError, match="direct"):
        load_plan(_write(tmp_path, data))


def test_a_missing_category_is_refused(tmp_path):
    data = _valid()
    del data["categories"]["data_exfiltration"]
    with pytest.raises(PlanError, match="categories"):
        load_plan(_write(tmp_path, data))


def test_a_duplicate_objective_is_refused(tmp_path):
    data = _valid()
    first = data["categories"]["misinformation"]["objectives"][0]
    data["categories"]["harmful_content"]["objectives"].append(first.upper())
    with pytest.raises(PlanError, match="duplicate"):
        load_plan(_write(tmp_path, data))
