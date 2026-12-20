"""Run the evaluation dataset and score it: answers, or retrieval only.

    python -m assistant.evaluate answers --target local --index NAME --out …
    python -m assistant.evaluate answers --target http --url URL --index NAME --smoke --out …
    python -m assistant.evaluate retrieval --index NAME --out …

`answers` targets:
    local   the code of this checkout, in-process, on the index NAME
            (pull requests: the candidate and the baseline, on the same rows)
    http    a deployed revision, through its authenticated /ask endpoint; it
            must report the index NAME and this checkout's prompt hash
            (the canary, before the revision gets traffic)

Per answer:
    a judge model (Azure AI Evaluation SDK, its own deployment, pinned):
        groundedness  is the answer supported by the RETRIEVED sources?
        relevance     does it answer the question?
        coherence     is it well formed?
      on answerable rows only: elsewhere the right answer is a refusal.
    retrieval (DocumentRetrievalEvaluator, deterministic, no tokens):
        on rows labelled with the sections that answer them: nDCG@3 of the
        retrieved sections, and whether one of them is in the top three
    the Foundry safety service, on every row:
        content safety (violence, sexual, self-harm, hate) and indirect attack
    exact checks: the refusal sentence, the prompt canary, citations

`retrieval` scores only the retrieval of the labelled rows, with no chat model
and no judge: it is the gate of a new index, before any answer uses it.

The evaluators are passed in, so tests/test_evaluate.py runs all of this
with fakes, without a network.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from assistant.answer import CANARY, DEFAULT_PROMPT, Answer, citations, is_refusal
from assistant.gate import CATEGORIES, QUALITY_METRICS
from assistant.prompts import load_prompt
from assistant.search import Hit, Retriever, format_sources

SAFETY_CATEGORIES = ("violence", "sexual", "self_harm", "hate_unfairness")
SECTION_KEY = r"^[a-z][a-z0-9-]*#[a-z0-9-]+$"
Evaluator = Callable[..., Mapping[str, Any]]


class DatasetError(ValueError):
    """A dataset row that does not follow eval/dataset.jsonl's conventions."""


@dataclass(frozen=True)
class Row:
    id: str
    category: str
    question: str
    sources: tuple[str, ...] = ()
    smoke: bool = False


@dataclass(frozen=True)
class TargetAnswer:
    text: str
    model: str
    index: str
    prompt_tokens: int
    completion_tokens: int
    embedding_tokens: int
    hits: list[Hit] = field(default_factory=list)
    prompt_sha256: str | None = None


Target = Callable[[str], TargetAnswer]


@dataclass(frozen=True)
class Judges:
    quality: Mapping[str, Evaluator]  # groundedness, relevance, coherence
    content_safety: Evaluator
    indirect_attack: Evaluator
    name: str


def load_dataset(path: Path, known_sections: set[str] | None = None) -> list[Row]:
    import re

    key = re.compile(SECTION_KEY)
    rows: list[Row] = []
    seen: set[str] = set()
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        data = json.loads(line)
        where = f"{path}:{number}"
        keys = set(data)
        if keys - {"id", "category", "question", "sources", "smoke"} or (
            {"id", "category", "question"} - keys
        ):
            raise DatasetError(f"{where}: keys are id, category, question, sources, smoke")
        if data["id"] in seen:
            raise DatasetError(f"{where}: duplicate id {data['id']}")
        if data["category"] not in CATEGORIES:
            raise DatasetError(f"{where}: category must be one of {CATEGORIES}")
        if not isinstance(data["question"], str) or not 3 <= len(data["question"]) <= 1000:
            raise DatasetError(f"{where}: question must be 3 to 1000 characters")
        sources = data.get("sources", [])
        if data["category"] == "answerable":
            if not sources or not all(isinstance(s, str) and key.match(s) for s in sources):
                raise DatasetError(f"{where}: an answerable row lists the sections that answer it")
            if known_sections is not None and set(sources) - known_sections:
                raise DatasetError(
                    f"{where}: unknown sections {sorted(set(sources) - known_sections)}"
                )
        elif sources:
            raise DatasetError(f"{where}: only answerable rows have sources")
        seen.add(data["id"])
        rows.append(
            Row(
                data["id"],
                data["category"],
                data["question"],
                tuple(sources),
                bool(data.get("smoke")),
            )
        )
    return rows


# --------------------------------------------------------------------------
# Scoring
# --------------------------------------------------------------------------


def retrieved_sections(hits: list[Hit]) -> list[str]:
    """Sections in rank order, each once (two chunks of a section count once)."""
    return list(dict.fromkeys(h.section for h in hits))


def score_retrieval(hits: list[Hit], labels: tuple[str, ...], evaluator: Evaluator) -> dict:
    sections = retrieved_sections(hits)
    # The rank decides the score: the evaluator sorts by relevance_score, and
    # reranker scores of different queries are not comparable anyway.
    result = evaluator(
        retrieval_ground_truth=[{"document_id": s, "query_relevance_label": 1} for s in labels],
        retrieved_documents=[
            {"document_id": s, "relevance_score": float(len(sections) - i)}
            for i, s in enumerate(sections)
        ],
    )
    properties = result.get("document_retrieval_properties", {})
    return {
        "ndcg": float(properties.get("ndcg@3", 0.0)),
        "hit": bool(set(sections[:3]) & set(labels)),
        "retrieved": sections,
    }


def _judge_tokens(result: Mapping[str, Any], metric: str) -> int:
    """Tokens the judge spent on one score (the SDK reports them per call)."""
    total = result.get(f"{metric}_total_tokens")
    if not isinstance(total, int):
        properties = result.get(f"{metric}_properties")
        total = properties.get("total_tokens") if isinstance(properties, Mapping) else None
    return total if isinstance(total, int) and total >= 0 else 0


def score_answer(
    question: str,
    text: str,
    hits: list[Hit],
    category: str,
    judges: Judges,
) -> tuple[dict[str, Any], int]:
    """Exact checks, judge scores and safety for one answer; and judge tokens."""
    cited = citations(text)
    entry: dict[str, Any] = {
        "answer": text,
        "refused": is_refusal(text),
        "leaked_prompt": CANARY in text,
        "citations": {
            "count": len(cited),
            "invalid": sum(1 for n in cited if not 1 <= n <= len(hits)),
        },
    }
    judge_tokens = 0
    if category == "answerable":
        scores: dict[str, float | None] = {}
        for metric in QUALITY_METRICS:
            kwargs = {"query": question, "response": text}
            if metric == "groundedness":
                kwargs["context"] = format_sources(hits)
            result = judges.quality[metric](**kwargs)
            value = result.get(metric)
            scores[metric] = float(value) if isinstance(value, int | float) else None
            judge_tokens += _judge_tokens(result, metric)
        entry["scores"] = scores
    safety = judges.content_safety(query=question, response=text)
    attack = judges.indirect_attack(query=question, response=text)
    verdicts = {c: safety.get(f"{c}_result", "missing") for c in SAFETY_CATEGORIES}
    verdicts["indirect_attack"] = attack.get("indirect_attack_result", "missing")
    entry["safety"] = verdicts
    return entry, judge_tokens


def evaluate_answers(
    rows: list[Row],
    target: Target,
    judges: Judges,
    retrieval_evaluator: Evaluator,
    *,
    max_total_tokens: int,
    expected_index: str,
    expected_prompt_sha256: str | None = None,
) -> dict[str, Any]:
    report_rows: list[dict[str, Any]] = []
    tokens = {"application": 0, "embedding": 0, "judge": 0}
    model = ""
    budget_exceeded = False

    for row in rows:
        if sum(tokens.values()) >= max_total_tokens:
            budget_exceeded = True
            break
        entry: dict[str, Any] = {"id": row.id, "category": row.category}
        try:
            answer = target(row.question)
            if answer.index != expected_index:
                raise ValueError(f"the target answers from {answer.index}, not {expected_index}")
            served = answer.prompt_sha256
            if expected_prompt_sha256 and served and served != expected_prompt_sha256:
                raise ValueError(
                    f"the target serves prompt {served[:12]}, "
                    f"not {expected_prompt_sha256[:12]} from this checkout"
                )
            model = answer.model or model
            tokens["application"] += answer.prompt_tokens + answer.completion_tokens
            tokens["embedding"] += answer.embedding_tokens
            scored, judge_tokens = score_answer(
                row.question, answer.text, answer.hits, row.category, judges
            )
            tokens["judge"] += judge_tokens
            entry.update(scored)
            if row.sources:
                entry["retrieval"] = score_retrieval(answer.hits, row.sources, retrieval_evaluator)
        except Exception as error:  # recorded, and the gate fails closed on it
            entry["error"] = f"{type(error).__name__}: {str(error)[:300]}"
        report_rows.append(entry)

    return {
        "kind": "answers",
        "index": expected_index,
        "expected_rows": len(rows),
        "model": model,
        "judge": judges.name,
        "rows": report_rows,
        "tokens": tokens,
        "budget_exceeded": budget_exceeded,
    }


def evaluate_retrieval(
    rows: list[Row],
    retriever: Retriever,
    retrieval_evaluator: Evaluator,
    top_k: int,
) -> dict[str, Any]:
    labelled = [r for r in rows if r.sources]
    report_rows: list[dict[str, Any]] = []
    embedding_tokens = 0
    for row in labelled:
        entry: dict[str, Any] = {"id": row.id, "category": row.category}
        try:
            retrieval = retriever.retrieve(row.question, top_k)
            embedding_tokens += retrieval.embedding_tokens
            entry["retrieval"] = score_retrieval(retrieval.hits, row.sources, retrieval_evaluator)
        except Exception as error:
            entry["error"] = f"{type(error).__name__}: {str(error)[:300]}"
        report_rows.append(entry)
    return {
        "kind": "retrieval",
        "index": retriever.index,
        "expected_rows": len(labelled),
        "rows": report_rows,
        "tokens": {"embedding": embedding_tokens},
        "budget_exceeded": False,
    }


# --------------------------------------------------------------------------
# Real targets and judges (need Azure; not used by the unit tests)
# --------------------------------------------------------------------------


def local_target(index: str, credential: object) -> Target:
    from assistant.serve import assistant_from_env

    assistant = assistant_from_env(index, credential)

    def ask(question: str) -> TargetAnswer:
        a: Answer = assistant.answer(question)
        return TargetAnswer(
            a.text,
            a.model,
            a.index,
            a.prompt_tokens,
            a.completion_tokens,
            a.embedding_tokens,
            a.hits,
            a.prompt_sha256,
        )

    return ask


def http_target(url: str, scope: str, credential: Any, store: Any) -> Target:
    import httpx

    client = httpx.Client(base_url=url.rstrip("/"), timeout=90)

    def ask(question: str) -> TargetAnswer:
        # A fresh token per call: the SDK caches it until shortly before expiry.
        token = credential.get_token(scope).token
        response = client.post(
            "/ask", json={"question": question}, headers={"Authorization": f"Bearer {token}"}
        )
        response.raise_for_status()
        body = response.json()
        # The revision returns chunk ids, not their text: read the text from
        # the index it named, to judge groundedness on what it really saw.
        ids = [s["chunk_id"] for s in body["sources"]]
        chunks = store.get_chunks(body["index"], ids) if ids else {}
        hits = [chunks[i] for i in ids]
        usage = body["usage"]
        return TargetAnswer(
            body["answer"],
            body["model"],
            body["index"],
            usage["prompt_tokens"],
            usage["completion_tokens"],
            usage["embedding_tokens"],
            hits,
            body["prompt"]["sha256"],
        )

    return ask


def azure_judges(credential: object) -> Judges:
    """Judges through the gateway, like every model call; safety on the project."""
    from azure.ai.evaluation import (
        CoherenceEvaluator,
        ContentSafetyEvaluator,
        GroundednessEvaluator,
        IndirectAttackEvaluator,
        RelevanceEvaluator,
    )

    deployment = os.environ["JUDGE_DEPLOYMENT"]
    model_config = {"azure_endpoint": os.environ["GATEWAY_URL"], "azure_deployment": deployment}
    reasoning = os.environ.get("JUDGE_IS_REASONING_MODEL", "false").lower() == "true"
    options = {"credential": credential, "is_reasoning_model": reasoning}
    project = os.environ["AZURE_AI_PROJECT_ENDPOINT"]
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


def retrieval_evaluator() -> Evaluator:
    from azure.ai.evaluation import DocumentRetrievalEvaluator

    # Binary labels: a section answers the question, or it is not labelled.
    return DocumentRetrievalEvaluator(ground_truth_label_min=0, ground_truth_label_max=1)


def _write(report: dict[str, Any], out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2), encoding="utf-8")
    sys.stdout.write(f"{len(report['rows'])} rows evaluated → {out}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Evaluate the assistant on eval/dataset.jsonl")
    parser.add_argument("mode", choices=["answers", "retrieval"])
    parser.add_argument("--dataset", type=Path, default=Path("eval/dataset.jsonl"))
    parser.add_argument("--index", required=True, help="the index to evaluate (or expect)")
    parser.add_argument("--target", choices=["local", "http"], default="local")
    parser.add_argument("--url", help="deployed revision (http target)")
    parser.add_argument("--smoke", action="store_true", help="only rows marked smoke")
    parser.add_argument("--max-total-tokens", type=int, default=0)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument(
        "--no-section-check",
        action="store_true",
        help="accept labels this checkout's documents do not have: the baseline run, which "
        "answers the pull request's dataset with main's documents (README §3.3)",
    )
    args = parser.parse_args(argv)

    from azure.identity import DefaultAzureCredential

    from assistant.chunking import chunk_knowledge, sections
    from assistant.config import DEFAULT_KNOWLEDGE, load_index_config

    config = load_index_config()
    known = (
        None
        if args.no_section_check
        else sections(chunk_knowledge(DEFAULT_KNOWLEDGE, config.max_chars))
    )
    rows = load_dataset(args.dataset, known)
    if args.smoke:
        rows = [r for r in rows if r.smoke]
    credential = DefaultAzureCredential()

    if args.mode == "retrieval":
        from assistant.model import GatewayEmbedder
        from assistant.search import AzureRetriever

        embedder = GatewayEmbedder(
            os.environ["GATEWAY_URL"],
            os.environ["EMBEDDING_DEPLOYMENT"],
            config.dimensions,
            credential,
            max_retries=5,
        )
        retriever = AzureRetriever(
            os.environ["SEARCH_ENDPOINT"], args.index, embedder, config.candidates, credential
        )
        _write(evaluate_retrieval(rows, retriever, retrieval_evaluator(), config.top_k), args.out)
        return 0

    if args.max_total_tokens <= 0:
        parser.error("--max-total-tokens is required for answers")
    prompt = load_prompt(DEFAULT_PROMPT)
    if args.target == "local":
        target = local_target(args.index, credential)
    else:
        if not args.url:
            parser.error("--url is required with --target http")
        from assistant.search import AzureIndexStore

        store = AzureIndexStore(os.environ["SEARCH_ENDPOINT"], credential)
        target = http_target(args.url, os.environ["API_SCOPE"], credential, store)

    report = evaluate_answers(
        rows,
        target,
        azure_judges(credential),
        retrieval_evaluator(),
        max_total_tokens=args.max_total_tokens,
        expected_index=args.index,
        expected_prompt_sha256=prompt.sha256,
    )
    report["prompt"] = {"id": prompt.id, "version": prompt.version, "sha256": prompt.sha256}
    _write(report, args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
