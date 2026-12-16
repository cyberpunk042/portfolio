"""Canary analysis against a stub Prometheus HTTP API."""

import json
import threading
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import pytest

from scripts.canary_analysis import main

CRITERIA = Path(__file__).parents[1] / "deploy" / "canary-analysis.json"


def _serve(series: dict[str, dict[str, float]]):
    """series[revision][metric] → value; the metric is inferred from the query text."""

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            promql = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)["query"][0]
            revision = promql.split('revision_name="')[1].split('"')[0]
            metric = (
                "p95_ms" if "histogram_quantile" in promql
                else "errors" if "5xx" in promql
                else "requests"
            )  # fmt: skip
            value = series.get(revision, {}).get(metric)
            result = [] if value is None else [{"metric": {}, "value": [0, str(value)]}]
            body = json.dumps(
                {"status": "success", "data": {"resultType": "vector", "result": result}}
            )
            self.send_response(200)
            self.send_header("content-type", "application/json")
            self.end_headers()
            self.wfile.write(body.encode())

        def log_message(self, *args):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


@pytest.mark.parametrize(
    ("canary", "expected"),
    [
        ({"requests": 1000, "errors": 2, "p95_ms": 110}, 0),  # healthy → promote
        ({"requests": 1000, "errors": 30, "p95_ms": 110}, 1),  # 3 % errors → roll back
        ({"requests": 1000, "errors": 2, "p95_ms": 400}, 1),  # latency regression → roll back
        ({"requests": 50, "errors": 0, "p95_ms": 100}, 2),  # too little traffic → wait
        ({}, 2),  # no series at all → wait, never promote
    ],
)
def test_decision(canary, expected):
    stable = {"requests": 9000, "errors": 9, "p95_ms": 100}
    server = _serve({"churn-predictor-00002": canary, "churn-predictor-00001": stable})
    try:
        url = f"http://127.0.0.1:{server.server_address[1]}"
        args = ["--prometheus", url, "--namespace", "churn-production", "--criteria", str(CRITERIA)]
        args += ["--canary", "churn-predictor-00002", "--stable", "churn-predictor-00001"]
        assert main(args) == expected
    finally:
        server.shutdown()


def test_rejects_injection_in_names():
    args = [
        "--prometheus",
        "http://127.0.0.1:1",
        "--namespace",
        'x"}[1h]) or vector(1',
        "--canary",
        "a",
    ]
    assert main([*args, "--stable", "b", "--criteria", str(CRITERIA)]) == 2
