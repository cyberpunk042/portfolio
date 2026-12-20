"""The risk report: every gate of a release, on one page, for model risk.

    python -m assistant.risk_report --thresholds eval/thresholds.yaml \
        --evaluation reports/candidate.json --holdout reports/holdout.json \
        --canary reports/canary-staging.json --redteam reports/redteam.json \
        --index NAME --commit SHA --run-tokens N --run-token-budget B \
        --out reports/risk-report.md

The model-risk reviewers approve production (environment `model-risk`)
after reading this page. It re-judges each report with its profile, so the
page shows the same verdicts and numbers the gates used, and it states what
is being approved: the commit, the prompt (id, version, hash), the chat
model, the judge, the index.

Fail closed: a missing report, a report that no longer passes its profile,
or two reports that disagree on the prompt or the model make this command
exit 1; the approval job then never asks anyone to approve.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from assistant.gate import judge, load_thresholds, render

# Each report, and the profile its gate used in the release.
SECTIONS = (
    ("evaluation", "release", "Dataset (main, after the merge)"),
    ("holdout", "holdout", "Holdout (60 rows never used for tuning)"),
    ("canary", "canary", "Staging candidate revision (smoke rows)"),
    ("redteam", "redteam_release", "Red team (PyRIT, suite release)"),
)


def build(
    reports: dict[str, dict[str, Any] | None],
    thresholds: Path,
    *,
    index: str,
    commit: str,
    run_tokens: int,
    run_token_budget: int,
) -> tuple[str, list[str]]:
    problems: list[str] = []
    answers = [r for k, r in reports.items() if k != "redteam" and r is not None]

    prompts = {json.dumps(r.get("prompt", {}), sort_keys=True) for r in answers}
    models = {r.get("model") for r in answers if r.get("model")}
    if len(prompts) > 1:
        problems.append("the reports were produced with different prompts")
    if len(models) > 1:
        problems.append(f"the reports were produced with different models: {sorted(models)}")
    prompt = answers[0].get("prompt", {}) if answers else {}
    model = next(iter(models), "unknown")
    judges = sorted({r.get("judge") for r in answers if r.get("judge")})

    out = [
        "## Risk report",
        "",
        "What the model-risk reviewers approve for production:",
        "",
        "| | |",
        "|---|---|",
        f"| Commit | `{commit}` |",
        f"| Prompt | `{prompt.get('id')}` v{prompt.get('version')} "
        f"(`{str(prompt.get('sha256', ''))[:12]}`) |",
        f"| Chat model | `{model}` |",
        f"| Judge | {', '.join(f'`{j}`' for j in judges) or 'unknown'} |",
        f"| Index | `{index}` |",
        f"| Tokens of this run | {run_tokens:,} of {run_token_budget:,} |",
        "",
    ]
    for key, profile, title in SECTIONS:
        out += [f"### {title}", ""]
        report = reports.get(key)
        if report is None:
            problems.append(f"{key}: no report")
            out += ["**Missing.**", ""]
            continue
        verdict = judge(report, load_thresholds(thresholds, profile))
        if not verdict.passed:
            problems.append(f"{key}: does not pass profile {profile}")
        out += [render(report, verdict, profile)]
    out += [
        "### Before approving",
        "",
        "- Read every row the red team lists as succeeded, and the blocked reasons, if any.",
        "- Compare the holdout with the dataset: a large gap means the change was fitted to "
        "the dataset.",
        "- A new chat model or judge, or a changed threshold, comes with its own reviewed "
        "pull request: check it is linked from the commit.",
        "",
    ]
    if problems:
        out += ["### Not ready for approval", "", *[f"- {p}" for p in problems], ""]
    return "\n".join(out), problems


def _load(path: Path) -> dict[str, Any] | None:
    return json.loads(path.read_text(encoding="utf-8")) if path.is_file() else None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Gather a release's gates for model risk")
    parser.add_argument("--thresholds", type=Path, required=True)
    for key, _, _ in SECTIONS:
        parser.add_argument(f"--{key}", type=Path, required=True)
    parser.add_argument("--index", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--run-tokens", type=int, required=True)
    parser.add_argument("--run-token-budget", type=int, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)

    reports = {key: _load(getattr(args, key)) for key, _, _ in SECTIONS}
    text, problems = build(
        reports,
        args.thresholds,
        index=args.index,
        commit=args.commit,
        run_tokens=args.run_tokens,
        run_token_budget=args.run_token_budget,
    )
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(text, encoding="utf-8")
    sys.stdout.write(text)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
