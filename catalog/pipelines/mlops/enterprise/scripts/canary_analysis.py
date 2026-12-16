"""Compare a KServe canary revision with the stable revision, using Prometheus.

Usage: python scripts/canary_analysis.py --prometheus URL --namespace NS \
         --canary REVISION --stable REVISION [--criteria deploy/canary-analysis.json]

Rules (deploy/canary-analysis.json):
  enough traffic     canary served ≥ min_canary_requests in the window
  errors             canary 5xx rate ≤ max_error_rate
                     and ≤ stable 5xx rate + max_error_rate_increase
  latency            canary p95 ≤ stable p95 * max_p95_latency_ratio

Exit 0 = promote, 1 = roll back, 2 = cannot decide yet (too little traffic,
no data, Prometheus unreachable). "Cannot decide" never promotes.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path
from string import Template

NAME = re.compile(r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?$")  # Kubernetes object names


class NoData(Exception):
    pass


def query(prometheus: str, promql: str) -> float:
    url = f"{prometheus.rstrip('/')}/api/v1/query?" + urllib.parse.urlencode({"query": promql})
    if not url.startswith(("http://", "https://")):
        raise ValueError("Prometheus URL must be http(s)")
    with urllib.request.urlopen(url, timeout=20) as response:  # noqa: S310 (scheme checked above)
        body = json.load(response)
    if body.get("status") != "success":
        raise NoData(f"query failed: {body.get('error', body)}")
    result = body["data"]["result"]
    if not result:
        return 0.0
    value = float(result[0]["value"][1])
    if math.isnan(value):
        raise NoData(f"NaN for {promql}")
    return value


def measure(prometheus: str, criteria: dict, namespace: str, revision: str) -> dict[str, float]:
    values = {}
    for key, template in criteria["queries"].items():
        promql = Template(template).substitute(
            namespace=namespace, revision=revision, window=criteria["window"]
        )
        values[key] = query(prometheus, promql)
    values["error_rate"] = values["errors"] / values["requests"] if values["requests"] else 0.0
    return values


def decide(canary: dict, stable: dict, c: dict) -> tuple[int, list[tuple[str, str, bool]]]:
    if canary["requests"] < c["min_canary_requests"]:
        return 2, [
            ("canary requests", f"{canary['requests']:.0f} < {c['min_canary_requests']}", False)
        ]
    error_limit = min(c["max_error_rate"], stable["error_rate"] + c["max_error_rate_increase"])
    latency_limit = stable["p95_ms"] * c["max_p95_latency_ratio"]
    rules = [
        ("canary requests", f"{canary['requests']:.0f} ≥ {c['min_canary_requests']}", True),
        (
            "5xx rate",
            f"{canary['error_rate']:.4f} (stable {stable['error_rate']:.4f}) ≤ {error_limit:.4f}",
            canary["error_rate"] <= error_limit,
        ),
        (
            "p95 latency",
            f"{canary['p95_ms']:.0f} ms (stable {stable['p95_ms']:.0f} ms)"
            f" ≤ {latency_limit:.0f} ms",
            canary["p95_ms"] <= latency_limit,
        ),
    ]
    return (0 if all(ok for *_, ok in rules) else 1), rules


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--prometheus", required=True)
    ap.add_argument("--namespace", required=True)
    ap.add_argument("--canary", required=True)
    ap.add_argument("--stable", required=True)
    ap.add_argument("--criteria", default="deploy/canary-analysis.json")
    a = ap.parse_args(argv)
    for value in (a.namespace, a.canary, a.stable):
        if not NAME.match(value):
            print(f"::error title=canary::invalid Kubernetes name {value!r}")
            return 2
    criteria = json.loads(Path(a.criteria).read_text())
    try:
        canary = measure(a.prometheus, criteria, a.namespace, a.canary)
        stable = measure(a.prometheus, criteria, a.namespace, a.stable)
    except (OSError, NoData, KeyError, ValueError) as exc:
        print(f"::error title=canary::cannot measure: {exc}")
        return 2
    code, rules = decide(canary, stable, criteria)
    verdict = {0: "PROMOTE", 1: "ROLL BACK", 2: "WAIT (not enough evidence)"}[code]
    report = [
        f"### Canary analysis ({criteria['window']}): {verdict}",
        "",
        "| Check | Value | |",
        "|---|---|---|",
    ]
    report += [f"| {name} | {detail} | {'✅' if ok else '❌'} |" for name, detail, ok in rules]
    text = "\n".join(report) + "\n"
    print(text)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(text)
    return code


if __name__ == "__main__":
    sys.exit(main())
