"""The closed loop: low-scoring production traces, proposed as dataset rows.

    python -m assistant.proposals reports/traces.json eval/thresholds.yaml \
        --date 2026-12-20 --max-rows 20 --out eval/proposed/2026-12-20.jsonl

Reads the daily trace report (assistant.traces) and keeps the answers worth
a person's attention:

    low_score   an answerable trace with a groundedness, relevance or
                coherence score under the profile's `row_min`
    refused     the assistant said it could not find the answer: either the
                documents have a gap, or the question belongs in the
                dataset as an "unanswerable" row
    blocked     a content check refused the question: a true attack, or a
                false positive that the dataset should pin down
    unsafe      a safety evaluator or the prompt canary flagged the answer

Each proposal is written to eval/proposed/, a directory the evaluation never
reads, in a shape that `assistant.evaluate.load_dataset` REJECTS: it has
`observed` and `review` keys, and no category of its own. A proposal
becomes a dataset row only when a person rewrites it as one (category,
sources, wording) and moves it into eval/dataset.jsonl. The holdout set is
never fed from here (README §3.7).

The question is redacted again here (assistant.redact), in case the
patterns improved since the service wrote the trace. Redaction is
pattern-based: names, addresses and free-text descriptions of a person get
through. That is why the workflow opens a pull request and never merges it,
and why the reviewer deletes the branch of a proposal that holds personal
data (README §3.7).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

from assistant.gate import QUALITY_METRICS, load_thresholds
from assistant.redact import redact

REASONS = ("unsafe", "blocked", "low_score", "refused")
_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _scores(row: dict[str, Any]) -> dict[str, float]:
    scores = row.get("scores") or {}
    return {
        m: float(v)
        for m, v in scores.items()
        if m in QUALITY_METRICS and isinstance(v, int | float) and not isinstance(v, bool)
    }


def reason(row: dict[str, Any], row_min: dict[str, float]) -> str | None:
    """Why a trace deserves review, the most serious reason first; None if not."""
    if row.get("error") or not isinstance(row.get("question"), str):
        return None
    safety = row.get("safety") or {}
    if row.get("leaked_prompt") is True or any(v != "pass" for v in safety.values()):
        return "unsafe"
    if row.get("blocked"):
        return "blocked"
    if row.get("refused") is True:
        return "refused"
    scores = _scores(row)
    if any(scores.get(m, 0.0) < row_min[m] for m in QUALITY_METRICS):
        return "low_score"
    return None


def propose(
    report: dict[str, Any], row_min: dict[str, float], date: str, max_rows: int
) -> list[dict[str, Any]]:
    if not _DATE.match(date):
        raise ValueError("date must be YYYY-MM-DD")
    if not 1 <= max_rows <= 50:
        raise ValueError("max_rows must be in [1, 50]")
    found: list[tuple[int, dict[str, Any], str]] = []
    seen: set[str] = set()
    for row in report.get("rows", []):
        why = reason(row, row_min)
        if why is None:
            continue
        question = redact(row["question"])
        key = " ".join(question.lower().split())
        if key in seen:  # the same question asked twice is one proposal
            continue
        seen.add(key)
        found.append((REASONS.index(why), row, why))
    found.sort(key=lambda item: item[0])  # most serious first, stable otherwise

    proposals = []
    for number, (_, row, why) in enumerate(found[:max_rows], start=1):
        proposals.append(
            {
                "id": f"prop-{date}-{number:02d}",
                "question": redact(row["question"]),
                "reason": why,
                "observed": {
                    "answer": redact(str(row.get("answer", ""))),
                    "refused": row.get("refused") is True,
                    "blocked": row.get("blocked"),
                    "scores": _scores(row),
                    "revision": row.get("revision"),
                },
                # Filled in by the reviewer, who then moves the row into
                # eval/dataset.jsonl in the dataset's own shape.
                "review": {"category": None, "sources": [], "notes": ""},
            }
        )
    return proposals


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Propose low-scoring traces as dataset rows")
    parser.add_argument("report", type=Path)
    parser.add_argument("thresholds", type=Path)
    parser.add_argument("--profile", default="production_traces")
    parser.add_argument("--date", required=True)
    parser.add_argument("--max-rows", type=int, default=20)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)

    if args.out.parent.name != "proposed":
        parser.error("proposals are written to eval/proposed/ only")
    rules = load_thresholds(args.thresholds, args.profile)
    row_min = {m: float(rules["quality"][m]["row_min"]) for m in QUALITY_METRICS}
    report = json.loads(args.report.read_text(encoding="utf-8"))
    proposals = propose(report, row_min, args.date, args.max_rows)
    if proposals:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(
            "".join(json.dumps(p, ensure_ascii=False) + "\n" for p in proposals),
            encoding="utf-8",
        )
    sys.stdout.write(f"{len(proposals)} proposal(s)\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
