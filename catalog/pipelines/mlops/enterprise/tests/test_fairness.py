import numpy as np
import pandas as pd

from scripts.check_fairness import assess, render

CRITERIA = {
    "max_recall_difference": 0.10,
    "confidence": 0.90,
    "bootstrap_resamples": 400,
    "min_group_positives": 100,
    "min_group_recall": 0.45,
    "max_selection_rate_ratio_gap": 0.25,
}


def _case(recall_by_group: dict[str, float], rows: int, seed: int = 0):
    """Labels with 30 % positives per group; predictions hit each group's target recall."""
    rng = np.random.default_rng(seed)
    y_true, y_pred, groups = [], [], []
    for group, recall in recall_by_group.items():
        truth = (rng.random(rows) < 0.3).astype(int)
        pred = truth.copy()
        positives = np.flatnonzero(truth)
        missed = rng.choice(positives, round(len(positives) * (1 - recall)), replace=False)
        pred[missed] = 0
        y_true += list(truth)
        y_pred += list(pred)
        groups += [group] * rows
    return pd.Series(y_true), pd.Series(y_pred), pd.Series(groups, name="age_band")


def test_equal_treatment_with_enough_data_passes():
    ok, result = assess(*_case({"18-29": 0.7, "30-49": 0.72, "50+": 0.69}, rows=2000), CRITERIA)
    assert ok, result
    assert result["equal_opportunity"] == "within"
    assert "PASS" in render(result, CRITERIA)


def test_one_group_left_behind_is_blocked():
    case = _case({"18-29": 0.75, "30-49": 0.74, "50+": 0.40}, rows=2000)
    ok, result = assess(*case, CRITERIA)
    assert not ok
    assert result["equal_opportunity"] == "exceeded"
    assert not result["checks"]["min_group_recall"]


def test_small_sample_near_the_limit_is_inconclusive_and_blocks():
    # A true gap of 0.08 is under the limit, but ~120 churners per group cannot show it.
    ok, result = assess(*_case({"18-29": 0.70, "30-49": 0.78}, rows=400), CRITERIA)
    assert not ok
    assert result["equal_opportunity"] == "inconclusive"
    low, high = result["recall_difference_interval"]
    assert low <= CRITERIA["max_recall_difference"] < high


def test_too_few_churners_fails_closed():
    ok, result = assess(*_case({"18-29": 0.7, "30-49": 0.7}, rows=200), CRITERIA)
    assert not ok
    assert not result["checks"]["enough_evidence"]
