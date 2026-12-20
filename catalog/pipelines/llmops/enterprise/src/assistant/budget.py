"""The hard token budget of one pipeline run, carried from job to job.

    python -m assistant.budget spent REPORT [REPORT ...] [--before N]
        prints N + the tokens the reports used (a job's running total)
    python -m assistant.budget remaining --budget B --spent N [--cap C]
        prints what the next job may spend: min(B - N, C); exits 1 when
        nothing is left, so the job stops before it calls a model
    python -m assistant.budget ceiling THRESHOLDS --profile P
        prints a profile's own ceiling (budget.max_total_tokens)

Each job of a release (index, evaluation, holdout, canaries, red team) runs
under a ceiling of its own (eval/thresholds.yaml). That bounds each job, not
the run: retries and re-runs add up. RUN_TOKEN_BUDGET bounds the run. Every
job receives the total spent before it (a job output, passed down through
`needs`), runs with `--max-total-tokens` set to what is left, and hands on
the new total. A job that would start with nothing left fails instead.

GitHub's "re-run failed jobs" re-uses the outputs of the jobs that passed,
so a re-run continues from the total those jobs reported: the budget holds
across re-runs of one run. A new run starts from zero.

Counted: every token an evaluation, canary or red-team report records.
Not counted: the embeddings of an index build (assistant.indexer), which
runs only when a document or the index settings change, and whose size is
bounded by the knowledge base, not by the run.

The gateway's per-caller token quota (infrastructure, llm-token-limit) is the
second, independent limit: it holds even if this accounting were wrong.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


class BudgetError(ValueError):
    """A report without a usable token count: the budget cannot be trusted."""


def report_tokens(report: dict[str, Any]) -> int:
    """All tokens a report says its run used (application, embedding, judge, scorer)."""
    tokens = report.get("tokens")
    if not isinstance(tokens, dict) or not tokens:
        raise BudgetError("the report has no token counts")
    total = 0
    for name, value in tokens.items():
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise BudgetError(f"token count {name!r} is not a non-negative integer")
        total += value
    return total


def spent(reports: list[dict[str, Any]], before: int = 0) -> int:
    if before < 0:
        raise BudgetError("the total spent before cannot be negative")
    return before + sum(report_tokens(r) for r in reports)


def remaining(budget: int, spent_so_far: int, cap: int | None = None) -> int:
    """Tokens the next job may use; 0 or less means stop."""
    if budget <= 0:
        raise BudgetError("the run budget must be positive")
    left = budget - spent_so_far
    return min(left, cap) if cap is not None else left


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="The token budget of one pipeline run")
    sub = parser.add_subparsers(dest="command", required=True)
    s = sub.add_parser("spent", help="running total after this job's reports")
    s.add_argument("reports", type=Path, nargs="+")
    s.add_argument("--before", type=int, default=0)
    r = sub.add_parser("remaining", help="what the next job may spend")
    r.add_argument("--budget", type=int, required=True)
    r.add_argument("--spent", type=int, required=True)
    r.add_argument("--cap", type=int, help="the job's own ceiling, if lower")
    c = sub.add_parser("ceiling", help="a profile's own token ceiling")
    c.add_argument("thresholds", type=Path)
    c.add_argument("--profile", required=True)
    args = parser.parse_args(argv)

    if args.command == "ceiling":
        from assistant.gate import load_thresholds

        rules = load_thresholds(args.thresholds, args.profile)
        sys.stdout.write(f"{int(rules['budget']['max_total_tokens'])}\n")
        return 0

    if args.command == "spent":
        reports = [json.loads(p.read_text(encoding="utf-8")) for p in args.reports]
        sys.stdout.write(f"{spent(reports, args.before)}\n")
        return 0

    left = remaining(args.budget, args.spent, args.cap)
    if left <= 0:
        sys.stderr.write(
            f"run token budget exhausted: {args.spent:,} of {args.budget:,} tokens spent\n"
        )
        return 1
    sys.stdout.write(f"{left}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
