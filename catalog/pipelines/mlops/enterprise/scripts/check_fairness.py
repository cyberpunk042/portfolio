"""Fairness gate: compare the model's behaviour across groups of a sensitive attribute.

Usage: python scripts/check_fairness.py --artifacts artifacts --criteria metrics/fairness.json \
         --out artifacts/fairness.json --report artifacts/FAIRNESS.md

The sensitive attribute (age_band) is not a model feature; it is kept in the
held-out rows only to measure this. Rules (metrics/fairness.json):

  equal opportunity   the recall difference between groups is within
                      max_recall_difference, judged on a bootstrap confidence
                      interval, not on the point estimate:
                        upper bound ≤ limit  → pass (demonstrably within)
                        lower bound > limit  → blocked (demonstrably unfair)
                        otherwise            → inconclusive: blocked, more
                                               evaluation data needed
  no group left out   every group's recall ≥ min_group_recall
  selection balance   min/max selection-rate ratio ≥ 1 - max_selection_rate_ratio_gap
  enough evidence     every group has ≥ min_group_positives actual churners in
                      the held-out rows (recall's denominator)

Why an interval: with ~90 churners per group, a recall gap has a standard
error of ~0.07, so a 0.10 limit cannot be judged on a point estimate. A
perfectly fair model fails it by chance, and an unfair one passes by chance.

Exit 0 = pass, 1 = blocked (unfair, inconclusive, or not enough evidence),
2 = bad input.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

import numpy as np
import pandas as pd
from fairlearn.metrics import MetricFrame, count, selection_rate
from sklearn.metrics import precision_score, recall_score

from churn import FEATURES, LABEL
from churn.model_io import load


def recall_gap_interval(
    y_true: pd.Series, y_pred: pd.Series, groups: pd.Series, resamples: int, confidence: float
) -> tuple[float, float]:
    """Percentile bootstrap of max-min recall across groups, resampling within each group."""
    rng = np.random.default_rng(0)  # fixed: the same inputs always give the same verdict
    truth, pred = y_true.to_numpy(), y_pred.to_numpy()
    members = [np.flatnonzero(groups.to_numpy() == g) for g in groups.unique()]
    gaps = np.empty(resamples)
    for i in range(resamples):
        recalls = []
        for idx in members:
            sample = rng.choice(idx, size=len(idx), replace=True)
            positives = truth[sample] == 1
            recalls.append(pred[sample][positives].mean() if positives.any() else 0.0)
        gaps[i] = max(recalls) - min(recalls)
    tail = (1 - confidence) / 2 * 100
    low, high = np.percentile(gaps, [tail, 100 - tail])
    return float(low), float(high)


def assess(
    y_true: pd.Series, y_pred: pd.Series, groups: pd.Series, criteria: dict
) -> tuple[bool, dict]:
    frame = MetricFrame(
        metrics={
            "rows": count,
            "positives": lambda t, p: int(t.sum()),
            "recall": lambda t, p: recall_score(t, p, zero_division=0),
            "precision": lambda t, p: precision_score(t, p, zero_division=0),
            "selection_rate": selection_rate,
        },
        y_true=y_true,
        y_pred=y_pred,
        sensitive_features=groups,
    )
    by_group = frame.by_group
    recall_diff = float(frame.difference()["recall"])
    low, high = recall_gap_interval(
        y_true, y_pred, groups, criteria["bootstrap_resamples"], criteria["confidence"]
    )
    limit = criteria["max_recall_difference"]
    if high <= limit:
        equal_opportunity = "within"
    elif low > limit:
        equal_opportunity = "exceeded"
    else:
        equal_opportunity = "inconclusive"
    min_recall = float(by_group["recall"].min())
    selection_ratio = float(frame.ratio()["selection_rate"])
    fewest = int(by_group["positives"].min())
    checks = {
        "enough_evidence": fewest >= criteria["min_group_positives"],
        "equal_opportunity": equal_opportunity == "within",
        "min_group_recall": min_recall >= criteria["min_group_recall"],
        "selection_balance": selection_ratio >= 1 - criteria["max_selection_rate_ratio_gap"],
    }
    result = {
        "sensitive_feature": groups.name,
        "passed": all(checks.values()),
        "checks": checks,
        "equal_opportunity": equal_opportunity,
        "recall_difference": round(recall_diff, 4),
        "recall_difference_interval": [round(low, 4), round(high, 4)],
        "confidence": criteria["confidence"],
        "min_group_recall": round(min_recall, 4),
        "selection_rate_ratio": round(selection_ratio, 4),
        "fewest_group_positives": fewest,
        "by_group": {
            str(g): {k: round(float(v), 4) for k, v in row.items()}
            for g, row in by_group.iterrows()
        },
    }
    return result["passed"], result


def render(result: dict, criteria: dict) -> str:
    verdict = "PASS" if result["passed"] else "BLOCKED"
    lines = [
        f"## Fairness over `{result['sensitive_feature']}`: {verdict}",
        "",
        "| Group | Rows | Churners | Recall | Precision | Selection rate |",
        "|---|---|---|---|---|---|",
    ]
    for group, m in result["by_group"].items():
        row = (
            f"{int(m['rows'])} | {int(m['positives'])} | {m['recall']} | {m['precision']}"
            f" | {m['selection_rate']}"
        )
        lines.append(f"| {group} | {row} |")
    c = result["checks"]
    rules = [
        (
            f"Recall difference {result['recall_difference']}, "
            f"{result['confidence']:.0%} interval {result['recall_difference_interval']}: "
            f"{result['equal_opportunity']}",
            f"interval ≤ {criteria['max_recall_difference']}",
            c["equal_opportunity"],
        ),
        (
            f"Lowest group recall {result['min_group_recall']}",
            f"≥ {criteria['min_group_recall']}",
            c["min_group_recall"],
        ),
        (
            f"Selection-rate ratio {result['selection_rate_ratio']}",
            f"≥ {1 - criteria['max_selection_rate_ratio_gap']:.2f}",
            c["selection_balance"],
        ),
        (
            f"Fewest churners in a group: {result['fewest_group_positives']}",
            f"≥ {criteria['min_group_positives']}",
            c["enough_evidence"],
        ),
    ]
    lines += ["", "| Rule | Limit | |", "|---|---|---|"]
    lines += [f"| {name} | {limit} | {'✅' if ok else '❌'} |" for name, limit, ok in rules]
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--artifacts", default="artifacts")
    ap.add_argument("--criteria", default="metrics/fairness.json")
    ap.add_argument("--out", default="artifacts/fairness.json")
    ap.add_argument("--report", default="artifacts/FAIRNESS.md")
    a = ap.parse_args(argv)
    try:
        criteria = json.loads(Path(a.criteria).read_text())
        art = Path(a.artifacts)
        holdout = pd.read_csv(art / "holdout.csv")
        threshold = float(
            json.loads((art / "training.json").read_text())["params"]["decision_threshold"]
        )
        model = load(art / "model.skops")
        groups = holdout[criteria["sensitive_feature"]].astype(str)
    except (OSError, KeyError, json.JSONDecodeError) as exc:
        print(f"::error title=fairness::cannot read inputs: {exc}")
        return 2
    y_pred = pd.Series((model.predict_proba(holdout[FEATURES])[:, 1] >= threshold).astype(int))
    passed, result = assess(holdout[LABEL], y_pred, groups, criteria)
    Path(a.out).write_text(json.dumps(result, indent=2) + "\n")
    report = render(result, criteria)
    Path(a.report).write_text(report)
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(report)
    if not passed:
        failed = [k for k, ok in result["checks"].items() if not ok]
        print(f"::error title=fairness::blocked by {', '.join(failed)}")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
