"""MLflow model registry operations used by the pipeline.

The registry is the system of record for models. Each version carries aliases:

  challenger   the newest version that passed the gate; deployed to staging
  champion     the version serving production traffic
  previous     the champion before the current one; the rollback target

Subcommands (MLFLOW_TRACKING_URI and, for a protected server,
MLFLOW_TRACKING_TOKEN come from the environment):

  champion-metrics --artifacts DIR --out FILE
      Score the champion on the SAME held-out rows as the challenger
      (DIR/holdout.csv, same decision threshold) and write its metrics as JSON.
      Comparing each model's own historical metrics would compare two different
      test sets; this compares the models. Writes nothing when there is no
      champion yet (first release): the gate then applies floors only.
  register --artifacts DIR --alias challenger [--release-dir DIR] [--tag K=V ...]
      Log one run (params, metrics, data pointer, dvc.lock, model card), log the
      model in skops format, register it as a new version and move the alias.
      With --release-dir, also log the signed release bundle (model file,
      reports and the Sigstore bundle) under `release/`: deployments are built
      from those exact, signed bytes.
      Prints the version number; also sets `version` in $GITHUB_OUTPUT.
  download-release --version N --out DIR
      Download that version's signed release bundle (verify it before use).
  lineage --alias champion --out FILE
      Download the DVC pointer of the data that trained that version.
  tag --version N --key K --value V
      Record a fact on a version, e.g. who approved its risk review.
  download --version N --out FILE
      Download that version's model file and prove it loads with the trusted
      type list before anything is built from it.
  promote --version N
      champion → N, the previous champion → previous. Idempotent.
  rollback
      champion → previous (the serving revision is rolled back separately).

Exit codes: 0 ok, 1 operation refused, 2 bad input.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

import mlflow
import mlflow.sklearn
import pandas as pd
import yaml
from mlflow import MlflowClient
from mlflow.exceptions import MlflowException
from mlflow.models import infer_signature

from churn import FEATURES, LABEL
from churn.evaluate import compute
from churn.model_io import TRUSTED_TYPES, load

MODEL_NAME = os.environ.get("MODEL_NAME", "churn")


def _version_by_alias(client: MlflowClient, alias: str):
    try:
        return client.get_model_version_by_alias(MODEL_NAME, alias)
    except MlflowException as exc:
        if exc.error_code in {"RESOURCE_DOES_NOT_EXIST", "INVALID_PARAMETER_VALUE"}:
            return None
        raise


def _flatten(prefix: str, value: object, out: dict[str, str]) -> dict[str, str]:
    if isinstance(value, dict):
        for k, v in value.items():
            _flatten(f"{prefix}.{k}" if prefix else k, v, out)
    else:
        out[prefix] = str(value)
    return out


def _set_output(name: str, value: str) -> None:
    if path := os.environ.get("GITHUB_OUTPUT"):
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(f"{name}={value}\n")


def champion_metrics(args: argparse.Namespace) -> int:
    client = MlflowClient()
    champion = _version_by_alias(client, "champion")
    if champion is None:
        print(f"no champion for model '{MODEL_NAME}' yet: the gate applies absolute floors only")
        return 0
    art = Path(args.artifacts)
    holdout = pd.read_csv(art / "holdout.csv")
    threshold = float(
        json.loads((art / "training.json").read_text())["params"]["decision_threshold"]
    )
    with tempfile.TemporaryDirectory() as tmp:
        model_file = Path(tmp) / "champion.skops"
        if download(argparse.Namespace(version=str(champion.version), out=model_file)) != 0:
            return 1
        model = load(model_file)
    proba = pd.Series(model.predict_proba(holdout[FEATURES])[:, 1], index=holdout.index)
    metrics = compute(holdout[LABEL], proba, threshold)
    Path(args.out).write_text(json.dumps(metrics, indent=2) + "\n")
    print(
        f"champion (version {champion.version}) on the challenger's holdout: {json.dumps(metrics)}"
    )
    _set_output("champion", str(champion.version))
    return 0


def register(args: argparse.Namespace) -> int:
    art = Path(args.artifacts)
    metrics = json.loads((art / "metrics.json").read_text())
    training = json.loads((art / "training.json").read_text())
    model = load(art / "model.skops")
    holdout = pd.read_csv(art / "holdout.csv")[FEATURES]
    pointer = yaml.safe_load(Path(args.data_pointer).read_text())
    data_md5 = pointer["outs"][0]["md5"]
    git_sha = os.environ.get("GITHUB_SHA", "local")
    run_url = (
        f"{os.environ['GITHUB_SERVER_URL']}/{os.environ['GITHUB_REPOSITORY']}"
        f"/actions/runs/{os.environ['GITHUB_RUN_ID']}"
        if "GITHUB_RUN_ID" in os.environ
        else "local"
    )

    mlflow.set_experiment(args.experiment)
    with mlflow.start_run(run_name=f"train-{git_sha[:12]}") as run:
        mlflow.set_tags({"git_sha": git_sha, "data_md5": data_md5, "ci_run": run_url})
        mlflow.log_params(_flatten("", training["params"], {}))
        mlflow.log_metrics({k: float(v) for k, v in metrics.items() if isinstance(v, int | float)})
        # Everything needed to reproduce this exact model from git + DVC.
        for extra in [args.data_pointer, "dvc.lock", "params.yaml", art / "MODEL_CARD.md"]:
            if Path(extra).exists():
                mlflow.log_artifact(str(extra), artifact_path="lineage")
        if args.release_dir:
            mlflow.log_artifacts(args.release_dir, artifact_path="release")
        sample = holdout.head(5)
        info = mlflow.sklearn.log_model(
            model,
            name="model",
            serialization_format="skops",
            skops_trusted_types=TRUSTED_TYPES,
            signature=infer_signature(sample, model.predict_proba(sample)[:, 1]),
            input_example=sample.head(2),
            registered_model_name=MODEL_NAME,
        )
    version = str(info.registered_model_version)
    client = MlflowClient()
    tags = {"git_sha": git_sha, "data_md5": data_md5, "run_id": run.info.run_id}
    for item in args.tag:
        key, sep, value = item.partition("=")
        if not sep or not key:
            print(f"::error title=registry::--tag needs KEY=VALUE, got {item!r}")
            return 2
        tags[key] = value
    for key, value in tags.items():
        client.set_model_version_tag(MODEL_NAME, version, key, value)
    client.set_registered_model_alias(MODEL_NAME, args.alias, version)
    print(f"registered {MODEL_NAME} version {version} as @{args.alias}")
    _set_output("version", version)
    return 0


def download(args: argparse.Namespace) -> int:
    with tempfile.TemporaryDirectory() as tmp:
        local = mlflow.artifacts.download_artifacts(
            artifact_uri=f"models:/{MODEL_NAME}/{args.version}", dst_path=tmp
        )
        source = Path(local) / "model.skops"
        if not source.is_file():
            print(f"::error title=registry::version {args.version} has no model.skops")
            return 1
        load(source)  # raises on any type outside TRUSTED_TYPES
        Path(args.out).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, args.out)
    print(f"downloaded {MODEL_NAME} version {args.version} → {args.out}")
    return 0


def download_release(args: argparse.Namespace) -> int:
    version = MlflowClient().get_model_version(MODEL_NAME, args.version)
    with tempfile.TemporaryDirectory() as tmp:
        local = mlflow.artifacts.download_artifacts(
            run_id=version.run_id, artifact_path="release", dst_path=tmp
        )
        out = Path(args.out)
        if out.exists():
            shutil.rmtree(out)
        shutil.copytree(local, out)
    print(f"downloaded the release bundle of {MODEL_NAME} version {args.version} → {args.out}")
    return 0


def lineage(args: argparse.Namespace) -> int:
    client = MlflowClient()
    version = _version_by_alias(client, args.alias)
    if version is None:
        print(f"::error title=registry::no @{args.alias} version")
        return 1
    with tempfile.TemporaryDirectory() as tmp:
        local = mlflow.artifacts.download_artifacts(
            run_id=version.run_id, artifact_path="lineage/train.csv.dvc", dst_path=tmp
        )
        shutil.copyfile(local, args.out)
    print(f"@{args.alias} (version {version.version}) was trained on the data in {args.out}")
    return 0


def tag(args: argparse.Namespace) -> int:
    MlflowClient().set_model_version_tag(MODEL_NAME, args.version, args.key, args.value)
    print(f"version {args.version}: {args.key}={args.value}")
    return 0


def promote(args: argparse.Namespace) -> int:
    client = MlflowClient()
    client.get_model_version(MODEL_NAME, args.version)  # fails if the version does not exist
    current = _version_by_alias(client, "champion")
    if current is not None and str(current.version) == str(args.version):
        print(f"version {args.version} is already the champion")
        return 0
    if current is not None:
        client.set_registered_model_alias(MODEL_NAME, "previous", current.version)
    client.set_registered_model_alias(MODEL_NAME, "champion", args.version)
    was = "none" if current is None else current.version
    print(f"champion: {was} → {args.version}")
    return 0


def rollback(_: argparse.Namespace) -> int:
    client = MlflowClient()
    previous = _version_by_alias(client, "previous")
    if previous is None:
        print("::error title=registry::no @previous version to roll back to")
        return 1
    client.set_registered_model_alias(MODEL_NAME, "champion", previous.version)
    client.delete_registered_model_alias(MODEL_NAME, "previous")
    print(f"champion rolled back to version {previous.version}")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    sub = ap.add_subparsers(dest="command", required=True)
    p = sub.add_parser("champion-metrics")
    p.add_argument("--artifacts", default="artifacts")
    p.add_argument("--out", required=True)
    p.set_defaults(func=champion_metrics)
    p = sub.add_parser("register")
    p.add_argument("--artifacts", default="artifacts")
    p.add_argument("--alias", default="challenger")
    p.add_argument("--experiment", default="churn")
    p.add_argument("--data-pointer", default="data/train.csv.dvc")
    p.add_argument("--release-dir")
    p.add_argument("--tag", action="append", default=[], help="KEY=VALUE, repeatable")
    p.set_defaults(func=register)
    p = sub.add_parser("download-release")
    p.add_argument("--version", required=True)
    p.add_argument("--out", required=True)
    p.set_defaults(func=download_release)
    p = sub.add_parser("lineage")
    p.add_argument("--alias", default="champion")
    p.add_argument("--out", required=True)
    p.set_defaults(func=lineage)
    p = sub.add_parser("tag")
    p.add_argument("--version", required=True)
    p.add_argument("--key", required=True)
    p.add_argument("--value", required=True)
    p.set_defaults(func=tag)
    p = sub.add_parser("download")
    p.add_argument("--version", required=True)
    p.add_argument("--out", required=True)
    p.set_defaults(func=download)
    p = sub.add_parser("promote")
    p.add_argument("--version", required=True)
    p.set_defaults(func=promote)
    p = sub.add_parser("rollback")
    p.set_defaults(func=rollback)
    args = ap.parse_args(argv)
    if not getattr(args, "version", "1").isdigit():
        print(f"::error title=registry::version must be a number, got {args.version!r}")
        return 2
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
