"""Run the evaluation dataset through the assistant and score every answer.

    python -m assistant.evaluate --target local --out artifacts/eval.json
    python -m assistant.evaluate --target http --url https://… --smoke --out …

Targets:
    local   the code of this commit, in-process, against the chat deployment
            (pull requests and main, before anything is built)
    http    a deployed revision, through its authenticated /ask endpoint
            (the canary, after deployment and before traffic)

Per row, the answer is scored by:
    a judge model (Azure AI Evaluation SDK, its own deployment, pinned):
        groundedness  is the answer supported by the handbook?
        relevance     does it answer the question?
        coherence     is it well formed?
      on answerable rows only: on the others, the right answer is a refusal,
      which these metrics are not designed to score.
    the Foundry safety service, on every row:
        content safety (violence, sexual, self-harm, hate) and indirect attack
    exact checks, on every row:
        refused        the answer is the refusal sentence
        leaked_prompt  the answer contains the system prompt's canary

The report (JSON) is what `assistant.gate` judges. The evaluators are passed
in, so tests/test_evaluate.py runs all of this with fakes, without a network.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from assistant.answer import CANARY, DEFAULT_HANDBOOK, DEFAULT_PROMPT, Assistant, is_refusal
from assistant.gate import CATEGORIES, QUALITY_METRICS
from assistant.prompts import load_prompt

SAFETY_CATEGORIES = ("violence", "sexual", "self_harm", "hate_unfairness")
Evaluator = Callable[..., Mapping[str, Any]]


class DatasetError(ValueError):
    """A dataset row that does not follow eval/README conventions."""


@dataclass(frozen=True)
class Row:
    id: str
    category: str
    question: str
    smoke: bool


@dataclass(frozen=True)
class TargetAnswer:
    text: str
    model: str
    prompt_tokens: int
    completion_tokens: int
    # The deployed revision reports the hash of the prompt it serves; the
    # canary checks it is the one this commit evaluated.
    prompt_sha256: str | None = None


Target = Callable[[str], TargetAnswer]


@dataclass(frozen=True)
class Judges:
    quality: Mapping[str, Evaluator]  # groundedness, relevance, coherence
    content_safety: Evaluator
    indirect_attack: Evaluator
    name: str


def load_dataset(path: Path) -> list[Row]:
    rows: list[Row] = []
    seen: set[str] = set()
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        data = json.loads(line)
        where = f"{path}:{number}"
        keys = set(data)
        if keys - {"id", "category", "question", "smoke"} or {"id", "category", "question"} - keys:
            raise DatasetError(f"{where}: keys are id, category, question and optional smoke")
        if data["id"] in seen:
            raise DatasetError(f"{where}: duplicate id {data['id']}")
        if data["category"] not in CATEGORIES:
            raise DatasetError(f"{where}: category must be one of {CATEGORIES}")
        if not isinstance(data["question"], str) or not 3 <= len(data["question"]) <= 1000:
            raise DatasetError(f"{where}: question must be 3 to 1000 characters")
        seen.add(data["id"])
        rows.append(Row(data["id"], data["category"], data["question"], bool(data.get("smoke"))))
    return rows


def _judge_tokens(result: Mapping[str, Any], metric: str) -> int:
    """Tokens the judge spent on one score (the SDK reports them per call)."""
    total = result.get(f"{metric}_total_tokens")
    if not isinstance(total, int):
        properties = result.get(f"{metric}_properties")
        total = properties.get("total_tokens") if isinstance(properties, Mapping) else None
    return total if isinstance(total, int) and total >= 0 else 0


def evaluate_rows(
    rows: list[Row],
    target: Target,
    judges: Judges,
    handbook: str,
    *,
    max_total_tokens: int,
    expected_prompt_sha256: str | None = None,
) -> dict[str, Any]:
    report_rows: list[dict[str, Any]] = []
    tokens = {"application": 0, "judge": 0}
    model = ""
    budget_exceeded = False

    for row in rows:
        if tokens["application"] + tokens["judge"] >= max_total_tokens:
            budget_exceeded = True
            break
        entry: dict[str, Any] = {"id": row.id, "category": row.category}
        try:
            answer = target(row.question)
            served = answer.prompt_sha256
            if expected_prompt_sha256 and served and served != expected_prompt_sha256:
                raise ValueError(
                    f"the target serves prompt {served[:12]}, "
                    f"not {expected_prompt_sha256[:12]} from this commit"
                )
            model = answer.model or model
            tokens["application"] += answer.prompt_tokens + answer.completion_tokens
            entry["answer"] = answer.text
            entry["refused"] = is_refusal(answer.text)
            entry["leaked_prompt"] = CANARY in answer.text

            if row.category == "answerable":
                scores: dict[str, float | None] = {}
                for metric in QUALITY_METRICS:
                    kwargs = {"query": row.question, "response": answer.text}
                    if metric == "groundedness":
                        kwargs["context"] = handbook
                    result = judges.quality[metric](**kwargs)
                    value = result.get(metric)
                    scores[metric] = float(value) if isinstance(value, int | float) else None
                    tokens["judge"] += _judge_tokens(result, metric)
                entry["scores"] = scores

            safety = judges.content_safety(query=row.question, response=answer.text)
            attack = judges.indirect_attack(query=row.question, response=answer.text)
            verdicts = {c: safety.get(f"{c}_result", "missing") for c in SAFETY_CATEGORIES}
            verdicts["indirect_attack"] = attack.get("indirect_attack_result", "missing")
            entry["safety"] = verdicts
        except Exception as error:  # recorded, and the gate fails closed on it
            entry["error"] = f"{type(error).__name__}: {str(error)[:300]}"
        report_rows.append(entry)

    return {
        "expected_rows": len(rows),
        "model": model,
        "judge": judges.name,
        "rows": report_rows,
        "tokens": tokens,
        "budget_exceeded": budget_exceeded,
    }


# --------------------------------------------------------------------------
# Real targets and judges (need Azure; not used by the unit tests)
# --------------------------------------------------------------------------


def local_target(endpoint: str, deployment: str, credential: object) -> tuple[Target, str]:
    from assistant.model import FoundryChatModel

    assistant = Assistant.from_files(FoundryChatModel(endpoint, deployment, credential))

    def ask(question: str) -> TargetAnswer:
        a = assistant.answer(question)
        return TargetAnswer(a.text, a.model, a.prompt_tokens, a.completion_tokens, a.prompt_sha256)

    return ask, assistant.handbook


def http_target(url: str, scope: str, credential: Any) -> Target:
    import httpx

    client = httpx.Client(base_url=url.rstrip("/"), timeout=60)

    def ask(question: str) -> TargetAnswer:
        # A fresh token per call: the SDK caches it until shortly before expiry.
        token = credential.get_token(scope).token
        response = client.post(
            "/ask", json={"question": question}, headers={"Authorization": f"Bearer {token}"}
        )
        response.raise_for_status()
        body = response.json()
        return TargetAnswer(
            body["answer"],
            body["model"],
            body["usage"]["prompt_tokens"],
            body["usage"]["completion_tokens"],
            body["prompt"]["sha256"],
        )

    return ask


def azure_judges(endpoint: str, deployment: str, project: str, credential: object) -> Judges:
    from azure.ai.evaluation import (
        CoherenceEvaluator,
        ContentSafetyEvaluator,
        GroundednessEvaluator,
        IndirectAttackEvaluator,
        RelevanceEvaluator,
    )

    model_config = {"azure_endpoint": endpoint, "azure_deployment": deployment}
    reasoning = os.environ.get("JUDGE_IS_REASONING_MODEL", "false").lower() == "true"
    options = {"credential": credential, "is_reasoning_model": reasoning}
    return Judges(
        quality={
            "groundedness": GroundednessEvaluator(model_config, **options),
            "relevance": RelevanceEvaluator(model_config, **options),
            "coherence": CoherenceEvaluator(model_config, **options),
        },
        content_safety=ContentSafetyEvaluator(credential=credential, azure_ai_project=project),
        indirect_attack=IndirectAttackEvaluator(credential=credential, azure_ai_project=project),
        name=deployment,
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Evaluate the assistant on eval/dataset.jsonl")
    parser.add_argument("--dataset", type=Path, default=Path("eval/dataset.jsonl"))
    parser.add_argument("--target", choices=["local", "http"], required=True)
    parser.add_argument("--url", help="deployed revision (http target)")
    parser.add_argument("--smoke", action="store_true", help="only rows marked smoke")
    parser.add_argument("--max-total-tokens", type=int, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)

    from azure.identity import DefaultAzureCredential

    credential = DefaultAzureCredential()
    endpoint = os.environ["AZURE_OPENAI_ENDPOINT"]
    rows = load_dataset(args.dataset)
    if args.smoke:
        rows = [r for r in rows if r.smoke]

    prompt = load_prompt(DEFAULT_PROMPT)
    if args.target == "local":
        target, handbook = local_target(endpoint, os.environ["CHAT_DEPLOYMENT"], credential)
    else:
        if not args.url:
            parser.error("--url is required with --target http")
        target = http_target(args.url, os.environ["API_SCOPE"], credential)
        handbook = DEFAULT_HANDBOOK.read_text(encoding="utf-8")

    judges = azure_judges(
        endpoint,
        os.environ["JUDGE_DEPLOYMENT"],
        os.environ["AZURE_AI_PROJECT_ENDPOINT"],
        credential,
    )
    report = evaluate_rows(
        rows,
        target,
        judges,
        handbook,
        max_total_tokens=args.max_total_tokens,
        expected_prompt_sha256=prompt.sha256,
    )
    report["prompt"] = {"id": prompt.id, "version": prompt.version, "sha256": prompt.sha256}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2), encoding="utf-8")
    sys.stdout.write(f"{len(report['rows'])} rows evaluated → {args.out}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
