"""HTTP API of the assistant.

    GET  /healthz   liveness; no model call (excluded from authentication)
    POST /ask       {"question": "..."} → the answer, its prompt and its usage

Authentication is done in front of this code, by Container Apps' built-in
Entra ID authentication (infrastructure README): a request without a valid
token never reaches it. The service itself keeps no secret.

One JSON line per answer goes to stdout, which Container Apps sends to Log
Analytics: prompt id, version and hash, model, tokens and latency. The
question and the answer are NOT logged: they are what customers typed, and
keeping them is a decision with its own retention rules (Scale-up, README §9).
"""

from __future__ import annotations

import json
import logging
import os
import sys
import time
from pathlib import Path

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from assistant.answer import DEFAULT_HANDBOOK, DEFAULT_PROMPT, Assistant

log = logging.getLogger("assistant")

MAX_QUESTION_CHARS = 1000


class Question(BaseModel):
    question: str = Field(min_length=3, max_length=MAX_QUESTION_CHARS)


class PromptRef(BaseModel):
    id: str
    version: int
    sha256: str


class Usage(BaseModel):
    prompt_tokens: int
    completion_tokens: int


class AnswerOut(BaseModel):
    answer: str
    model: str
    prompt: PromptRef
    usage: Usage


def _emit(record: dict[str, object]) -> None:
    sys.stdout.write(json.dumps(record, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def create_app(assistant: Assistant) -> FastAPI:
    app = FastAPI(title="Ledgerly support assistant", docs_url=None, redoc_url=None)

    @app.get("/healthz")
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    @app.post("/ask")
    def ask(body: Question) -> AnswerOut:
        started = time.perf_counter()
        try:
            answer = assistant.answer(body.question)
        except Exception as exc:
            # The model's error message (and so a traceback) may echo the
            # question; log the error's type only.
            log.error("model call failed: %s", type(exc).__name__)
            raise HTTPException(status_code=502, detail="The model is unavailable.") from None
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
                "model": answer.model,
                "prompt_tokens": answer.prompt_tokens,
                "completion_tokens": answer.completion_tokens,
                "latency_ms": round((time.perf_counter() - started) * 1000),
            }
        )
        if empty:
            raise HTTPException(status_code=502, detail="The model returned no answer.")
        return AnswerOut(
            answer=answer.text,
            model=answer.model,
            prompt=PromptRef(
                id=answer.prompt_id, version=answer.prompt_version, sha256=answer.prompt_sha256
            ),
            usage=Usage(
                prompt_tokens=answer.prompt_tokens, completion_tokens=answer.completion_tokens
            ),
        )

    return app


def app_from_env() -> FastAPI:
    """The production app: settings from the environment (Container Apps)."""
    from assistant.model import FoundryChatModel

    model = FoundryChatModel(
        endpoint=os.environ["AZURE_OPENAI_ENDPOINT"],
        deployment=os.environ["CHAT_DEPLOYMENT"],
    )
    assistant = Assistant.from_files(
        model,
        prompt_path=Path(os.environ.get("PROMPT_PATH", DEFAULT_PROMPT)),
        handbook_path=Path(os.environ.get("HANDBOOK_PATH", DEFAULT_HANDBOOK)),
    )
    return create_app(assistant)
