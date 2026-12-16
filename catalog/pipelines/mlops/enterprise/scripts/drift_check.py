"""Data drift between the champion's training data and recent production inputs.

Usage: python scripts/drift_check.py --reference data/train.csv --current current.csv \
         --policy metrics/drift.json --out drift.json --report drift.html

Uses Evidently's DataDriftPreset on the model's features only. Writes a JSON
summary and the HTML report, and appends a table to $GITHUB_STEP_SUMMARY.

Exit 0 = no drift, 1 = drift (retraining should run), 2 = cannot decide
(bad input or too few production rows: the nightly job fails loudly rather
than reporting "no drift" on no evidence).
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

import pandas as pd
from evidently import Report
from evidently.presets import DataDriftPreset

from churn import FEATURES


def detect(reference: pd.DataFrame, current: pd.DataFrame, policy: dict):
    snapshot = Report([DataDriftPreset(drift_share=policy["drifted_share_trigger"])]).run(
        current_data=current[FEATURES], reference_data=reference[FEATURES]
    )
    columns: dict[str, dict] = {}
    share = 0.0
    for metric in snapshot.dict()["metrics"]:
        config = metric.get("config", {})
        if config.get("type", "").endswith("DriftedColumnsCount"):
            share = float(metric["value"]["share"])
        elif config.get("type", "").endswith("ValueDrift"):
            threshold = float(config["threshold"])
            value = float(metric["value"])
            # Evidently picks the test from the sample size: statistical tests
            # (K-S, chi-square: drift when the p-value is BELOW the threshold)
            # for small samples, distances (Wasserstein, Jensen-Shannon: drift
            # when the distance is AT OR ABOVE it) for large ones.
            is_p_value = "p_value" in config["method"]
            columns[config["column"]] = {
                "method": config["method"],
                "score": round(value, 4),
                "threshold": threshold,
                "drifted": value < threshold if is_p_value else value >= threshold,
            }
    result = {
        "drifted": share >= policy["drifted_share_trigger"],
        "drifted_share": round(share, 4),
        "trigger": policy["drifted_share_trigger"],
        "rows": {"reference": len(reference), "current": len(current)},
        "columns": columns,
    }
    return result, snapshot


def render(result: dict) -> str:
    verdict = "DRIFT: retraining requested" if result["drifted"] else "no drift"
    lines = [
        f"### Data drift: {verdict}",
        "",
        f"{result['drifted_share']:.0%} of features drifted (trigger ≥ {result['trigger']:.0%}); "
        f"reference {result['rows']['reference']} rows, "
        f"production {result['rows']['current']} rows.",
        "",
        "| Feature | Method | Score | Threshold | Drifted |",
        "|---|---|---|---|---|",
    ]
    for name, c in result["columns"].items():
        mark = "⚠️" if c["drifted"] else "—"
        lines.append(f"| {name} | {c['method']} | {c['score']} | {c['threshold']} | {mark} |")
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--reference", required=True)
    ap.add_argument("--current", required=True)
    ap.add_argument("--policy", default="metrics/drift.json")
    ap.add_argument("--out", default="drift.json")
    ap.add_argument("--report", default="drift.html")
    a = ap.parse_args(argv)
    try:
        policy = json.loads(Path(a.policy).read_text())
        reference = pd.read_csv(a.reference)
        current = pd.read_csv(a.current)
        missing = sorted(set(FEATURES) - set(current.columns))
        if missing:
            raise KeyError(f"production sample lacks {missing}")
    except (OSError, KeyError, json.JSONDecodeError) as exc:
        print(f"::error title=drift::cannot read inputs: {exc}")
        return 2
    if len(current) < policy["min_current_rows"]:
        print(
            f"::error title=drift::only {len(current)} production rows"
            f" (< {policy['min_current_rows']})"
        )
        return 2
    result, snapshot = detect(reference, current, policy)
    snapshot.save_html(a.report)
    Path(a.out).write_text(json.dumps(result, indent=2) + "\n")
    report = render(result)
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(report)
    return 1 if result["drifted"] else 0


if __name__ == "__main__":
    sys.exit(main())
