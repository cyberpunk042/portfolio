"""The scheduled production evaluation: score a sample of real answers.

    python -m assistant.traces --workspace-id ID --app NAME --hours 24 \
        --max-rows 100 --out reports/traces.json

Reads the trace records the service wrote (assistant.serve: sampled, already
redacted) from Log Analytics, re-reads the chunks each answer was given from
the index it named, and scores every answer as the pull-request gate does:
groundedness on what the model really saw, relevance, coherence, safety.
`assistant.gate --profile production_traces` then decides whether to alert.

The questions were typed by customers: the report is personal data. The
workflow keeps it as an artefact for 7 days. The closed loop
(assistant.proposals) proposes the low-scoring ones as dataset rows in a
pull request that a person reviews; turning a trace into a dataset row
stays a human decision (README §3.7).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from datetime import timedelta
from pathlib import Path
from typing import Any

from assistant.evaluate import Judges, score_answer
from assistant.search import IndexStore

_APP = re.compile(r"^[a-z][a-z0-9-]{0,31}$")

# The environment routes console logs through an Azure Monitor diagnostic
# setting (infrastructure modules/environment/app.tf) into the
# resource-specific table, one stdout line per row in Log (Microsoft Learn:
# "Change Azure Container Apps logging from Log Analytics to Azure Monitor").
QUERY = """
ContainerAppConsoleLogs
| where ContainerAppName == '{app}'
| where Log startswith '{{"event":"trace"'
| project TimeGenerated, RevisionName, Log
| order by TimeGenerated desc
| take {max_rows}
"""


def build_query(app: str, max_rows: int) -> str:
    # The app name is interpolated into the query: accept only what a
    # Container App name can be, so it can never close the string.
    if not _APP.match(app):
        raise ValueError("not a Container App name")
    if not 1 <= max_rows <= 1000:
        raise ValueError("max_rows must be in [1, 1000]")
    return QUERY.format(app=app, max_rows=max_rows)


def parse_traces(lines: list[tuple[str, str]]) -> list[dict[str, Any]]:
    """(revision, Log) pairs → trace records; malformed lines are skipped."""
    traces = []
    for revision, line in lines:
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        if record.get("event") == "trace" and isinstance(record.get("chunk_ids"), list):
            record["revision"] = revision
            traces.append(record)
    return traces


def evaluate_traces(traces: list[dict[str, Any]], store: IndexStore, judges: Judges) -> dict:
    rows: list[dict[str, Any]] = []
    tokens = {"judge": 0}
    for number, trace in enumerate(traces, start=1):
        entry: dict[str, Any] = {
            "id": f"trace-{number:03d}",
            "revision": trace["revision"],
            # Already redacted by the service (assistant.serve.trace_record).
            "question": trace["question"],
            "blocked": trace.get("blocked"),
        }
        try:
            chunks = store.get_chunks(trace["index"], trace["chunk_ids"])
            hits = [chunks[i] for i in trace["chunk_ids"]]
            scored, judge_tokens = score_answer(
                trace["question"], trace["answer"], hits, "answerable", judges
            )
            # A refusal is not scored for quality: it is counted.
            entry["category"] = "refused" if scored["refused"] else "answerable"
            if scored["refused"]:
                scored.pop("scores", None)
            else:
                tokens["judge"] += judge_tokens
            entry.update(scored)
        except Exception as error:
            entry["category"] = "answerable"
            entry["error"] = f"{type(error).__name__}: {str(error)[:300]}"
        rows.append(entry)
    return {
        "kind": "answers",
        "index": ", ".join(sorted({t["index"] for t in traces})) or "none",
        "expected_rows": len(traces),
        "model": ", ".join(sorted({t.get("model", "") for t in traces})),
        "judge": judges.name,
        "rows": rows,
        "tokens": tokens,
        "budget_exceeded": False,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Evaluate sampled production traces")
    parser.add_argument("--workspace-id", required=True)
    parser.add_argument("--app", required=True)
    parser.add_argument("--hours", type=int, default=24)
    parser.add_argument("--max-rows", type=int, default=100)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)

    from azure.identity import DefaultAzureCredential
    from azure.monitor.query import LogsQueryClient, LogsQueryStatus

    from assistant.evaluate import azure_judges
    from assistant.search import AzureIndexStore

    credential = DefaultAzureCredential()
    result = LogsQueryClient(credential).query_workspace(
        args.workspace_id,
        build_query(args.app, args.max_rows),
        timespan=timedelta(hours=args.hours),
    )
    if result.status != LogsQueryStatus.SUCCESS:
        raise SystemExit("the Log Analytics query returned partial results")
    table = result.tables[0]
    lines = [(row["RevisionName"], row["Log"]) for row in table.rows]
    traces = parse_traces(lines)

    store = AzureIndexStore(os.environ["SEARCH_ENDPOINT"], credential)
    report = evaluate_traces(traces, store, azure_judges(credential))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2), encoding="utf-8")
    sys.stdout.write(f"{len(traces)} traces evaluated → {args.out}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
