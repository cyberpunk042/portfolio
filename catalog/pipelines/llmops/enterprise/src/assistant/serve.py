"""HTTP API of the assistant.

    GET  /healthz   liveness; no model call (excluded from authentication)
    POST /ask       {"question": "..."} → the answer, its sources, the prompt
                    and index it used, and its token usage

Authentication is done in front of this code, by Container Apps' built-in
Entra ID authentication (infrastructure README): a request without a valid
token never reaches it. The service itself keeps no secret.

Every answer writes one JSON line to stdout, which Container Apps sends to
Log Analytics: prompt id, version and hash, index, model, tokens, latency,
and `blocked` (gateway, model or null) when a content check refused the
question. The question and the answer are not in it.

A SAMPLE of answers (TRACE_SAMPLE_RATE, default 2 %) also writes a trace:
the question and the answer REDACTED (assistant.redact), the chunk ids that
were retrieved and the sections cited. The scheduled production evaluation
reads these (README §3.6). Traces are personal data: the workspace keeps
them for a limited time, set in the infrastructure.
"""

from __future__ import annotations

import json
import logging
import os
import secrets
import sys
import time
from pathlib import Path

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from assistant.answer import DEFAULT_PROMPT, Answer, Assistant
from assistant.redact import redact

log = logging.getLogger("assistant")

MAX_QUESTION_CHARS = 1000


class Question(BaseModel):
    question: str = Field(min_length=3, max_length=MAX_QUESTION_CHARS)


class PromptRef(BaseModel):
    id: str
    version: int
    sha256: str


class Source(BaseModel):
    n: int
    section: str
    chunk_id: str


class Usage(BaseModel):
    prompt_tokens: int
    completion_tokens: int
    embedding_tokens: int


class AnswerOut(BaseModel):
    answer: str
    model: str
    index: str
    sources: list[Source]
    prompt: PromptRef
    usage: Usage
    # "gateway" or "model" when a content check refused the question.
    blocked: str | None = None


def _emit(record: dict[str, object]) -> None:
    sys.stdout.write(json.dumps(record, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def sampled(rate: float) -> bool:
    """True for about `rate` of calls (0 ≤ rate ≤ 1)."""
    return secrets.randbelow(1_000_000) < round(rate * 1_000_000)


def trace_record(question: str, answer: Answer) -> dict[str, object]:
    return {
        "event": "trace",
        "question": redact(question),
        "answer": redact(answer.text),
        "index": answer.index,
        "chunk_ids": [h.chunk_id for h in answer.hits],
        "cited_sections": answer.cited_sections,
        "prompt_id": answer.prompt_id,
        "prompt_version": answer.prompt_version,
        "prompt_sha256": answer.prompt_sha256,
        "model": answer.model,
        "blocked": answer.blocked,
    }


def create_app(assistant: Assistant, trace_sample_rate: float = 0.0) -> FastAPI:
    if not 0.0 <= trace_sample_rate <= 1.0:
        raise ValueError("trace_sample_rate must be between 0 and 1")
    app = FastAPI(title="Ledgerly documentation assistant", docs_url=None, redoc_url=None)

    @app.get("/healthz")
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    @app.post("/ask")
    def ask(body: Question) -> AnswerOut:
        started = time.perf_counter()
        try:
            answer = assistant.answer(body.question)
        except Exception as exc:
            # The error message (and so a traceback) of the search service or
            # the gateway may echo the question; log the error's type only.
            log.error("answer failed: %s", type(exc).__name__)
            raise HTTPException(status_code=502, detail="The assistant is unavailable.") from None
        # A reasoning model that spends max_completion_tokens on reasoning
        # returns no text: the tokens are spent, so they are logged, but an
        # empty answer is an error, not a reply.
        empty = not answer.text
        _emit(
            {
                "event": "empty_answer" if empty else "answer",
                "prompt_id": answer.prompt_id,
                "prompt_version": answer.prompt_version,
                "prompt_sha256": answer.prompt_sha256,
                "index": answer.index,
                "model": answer.model,
                "sources": len(answer.hits),
                "invalid_citations": len(answer.invalid_citations),
                "blocked": answer.blocked,
                "prompt_tokens": answer.prompt_tokens,
                "completion_tokens": answer.completion_tokens,
                "embedding_tokens": answer.embedding_tokens,
                "latency_ms": round((time.perf_counter() - started) * 1000),
            }
        )
        if empty:
            raise HTTPException(status_code=502, detail="The model returned no answer.")
        if sampled(trace_sample_rate):
            _emit(trace_record(body.question, answer))
        return AnswerOut(
            answer=answer.text,
            model=answer.model,
            index=answer.index,
            sources=[
                Source(n=n, section=h.section, chunk_id=h.chunk_id)
                for n, h in enumerate(answer.hits, start=1)
            ],
            prompt=PromptRef(
                id=answer.prompt_id, version=answer.prompt_version, sha256=answer.prompt_sha256
            ),
            usage=Usage(
                prompt_tokens=answer.prompt_tokens,
                completion_tokens=answer.completion_tokens,
                embedding_tokens=answer.embedding_tokens,
            ),
            blocked=answer.blocked,
        )

    return app


def assistant_from_env(index: str, credential: object | None = None) -> Assistant:
    """The production assistant on one index; settings from the environment."""
    from azure.identity import DefaultAzureCredential

    from assistant.config import load_index_config
    from assistant.model import GatewayChatModel, GatewayEmbedder
    from assistant.search import AzureRetriever

    credential = credential or DefaultAzureCredential()
    config_path = os.environ.get("INDEX_CONFIG_PATH")
    config = load_index_config(Path(config_path)) if config_path else load_index_config()
    gateway = os.environ["GATEWAY_URL"]
    embedder = GatewayEmbedder(
        gateway, os.environ["EMBEDDING_DEPLOYMENT"], config.dimensions, credential
    )
    retriever = AzureRetriever(
        os.environ["SEARCH_ENDPOINT"], index, embedder, config.candidates, credential
    )
    model = GatewayChatModel(gateway, os.environ["CHAT_DEPLOYMENT"], credential)
    return Assistant.from_files(
        model,
        retriever,
        config.top_k,
        prompt_path=Path(os.environ.get("PROMPT_PATH", DEFAULT_PROMPT)),
    )


def app_from_env() -> FastAPI:
    """The production app (Container Apps). SEARCH_INDEX is set per revision
    by the release job: a revision and the index it was tested with are
    deployed, promoted and rolled back together."""
    rate = float(os.environ.get("TRACE_SAMPLE_RATE", "0.02"))
    return create_app(assistant_from_env(os.environ["SEARCH_INDEX"]), trace_sample_rate=rate)
