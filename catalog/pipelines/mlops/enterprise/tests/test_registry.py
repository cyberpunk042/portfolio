"""Registry flow against a real, throwaway MLflow tracking server.

The server runs with the same shape as production: a SQL backend store and
proxied artifact storage, reached over HTTP by the mlflow-skinny client.
"""

import json
import os
import socket
import subprocess
import sys
import time
import urllib.request

import pytest

from scripts import registry
from scripts.make_synthetic_data import generate


@pytest.fixture
def tracking_server(tmp_path):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    env = {**os.environ, "MLFLOW_DISABLE_TELEMETRY": "true"}
    server = subprocess.Popen(
        [
            sys.executable, "-m", "mlflow", "server",
            "--host", "127.0.0.1", "--port", str(port), "--workers", "1",
            "--backend-store-uri", f"sqlite:///{tmp_path}/mlflow.db",
            "--artifacts-destination", (tmp_path / "artifacts-store").as_uri(),
        ],
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )  # fmt: skip
    url = f"http://127.0.0.1:{port}"
    try:
        for _ in range(120):
            try:
                urllib.request.urlopen(f"{url}/health", timeout=1)
                break
            except OSError:
                time.sleep(0.5)
        else:
            pytest.fail("MLflow server did not start")
        yield url
    finally:
        server.terminate()
        server.wait(timeout=30)


@pytest.fixture
def workspace(tmp_path, monkeypatch, tracking_server):
    ws = tmp_path / "ws"
    ws.mkdir()
    monkeypatch.chdir(ws)
    monkeypatch.setenv("MLFLOW_TRACKING_URI", tracking_server)
    monkeypatch.setenv("MLFLOW_DISABLE_TELEMETRY", "true")
    for var in ["GITHUB_OUTPUT", "GITHUB_RUN_ID", "GITHUB_SHA"]:
        monkeypatch.delenv(var, raising=False)
    (ws / "data").mkdir()
    generate(rows=1500, seed=11).to_csv(ws / "data/train.csv", index=False)
    (ws / "data/train.csv.dvc").write_text("outs:\n- md5: 0123abcd\n  path: train.csv\n")
    (ws / "params.yaml").write_text(
        "seed: 1\nholdout_fraction: 0.2\ndecision_threshold: 0.35\nmodel: {max_iter: 30}\n"
    )
    return ws


def _train_and_evaluate(ws):
    for module, extra in [("churn.train", ["--data", "data/train.csv"]), ("churn.evaluate", [])]:
        subprocess.run([sys.executable, "-m", module, *extra], cwd=ws, check=True)
    assert json.loads((ws / "artifacts/metrics.json").read_text())["roc_auc"] > 0.5


def test_full_lifecycle(workspace, capsys):
    _train_and_evaluate(workspace)
    # No champion yet: nothing written, the gate falls back to floors.
    assert registry.main(["champion-metrics", "--out", "champion.json"]) == 0
    assert not (workspace / "champion.json").exists()

    assert registry.main(["register"]) == 0
    assert registry.main(["promote", "--version", "1"]) == 0
    assert registry.main(["promote", "--version", "1"]) == 0  # idempotent
    assert registry.main(["champion-metrics", "--out", "champion.json"]) == 0
    champion = json.loads((workspace / "champion.json").read_text())
    challenger = json.loads((workspace / "artifacts/metrics.json").read_text())
    # Same model, same holdout rows → identical scores: the comparison is fair.
    assert champion == challenger

    assert registry.main(["register"]) == 0
    assert registry.main(["promote", "--version", "2"]) == 0
    client = registry.MlflowClient()
    assert client.get_model_version_by_alias("churn", "champion").version == "2"
    assert client.get_model_version_by_alias("churn", "previous").version == "1"
    assert client.get_model_version("churn", "2").tags["data_md5"] == "0123abcd"

    assert registry.main(["download", "--version", "2", "--out", "out/model.skops"]) == 0
    assert (workspace / "out/model.skops").stat().st_size > 0

    # Enterprise additions: release bundle, lineage pointer, tags.
    release = workspace / "release"
    release.mkdir()
    (release / "model.skops").write_bytes((workspace / "out/model.skops").read_bytes())
    (release / "release.sig").write_text("{}")
    assert registry.main(["register", "--release-dir", "release", "--tag", "trigger=drift"]) == 0
    assert client.get_model_version("churn", "3").tags["trigger"] == "drift"
    assert registry.main(["download-release", "--version", "3", "--out", "got"]) == 0
    assert sorted(p.name for p in (workspace / "got").iterdir()) == ["model.skops", "release.sig"]
    assert registry.main(["lineage", "--alias", "challenger", "--out", "pointer.dvc"]) == 0
    assert "0123abcd" in (workspace / "pointer.dvc").read_text()
    assert registry.main(["tag", "--version", "3", "--key", "risk_review", "--value", "a"]) == 0
    assert client.get_model_version("churn", "3").tags["risk_review"] == "a"

    assert registry.main(["rollback"]) == 0
    assert client.get_model_version_by_alias("churn", "champion").version == "1"
    assert registry.main(["rollback"]) == 1  # no second rollback without a new promotion


def test_rejects_non_numeric_version(workspace):
    assert registry.main(["promote", "--version", "latest"]) == 2
