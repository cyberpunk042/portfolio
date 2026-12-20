from __future__ import annotations

from collections.abc import Iterable
from pathlib import Path
from typing import Any

import pytest

from assistant.answer import REFUSAL, Assistant
from assistant.model import Completion, ContentBlocked, Embeddings
from assistant.search import Hit, Retrieval

ROOT = Path(__file__).resolve().parents[1]

HITS = [
    Hit(
        "plans--plans--1",
        "plans#plans",
        "Plans and prices — Plans\n\n- **Pro**: 15 USD per month",
        3.1,
    ),
    Hit(
        "billing--refunds--1",
        "billing#refunds",
        "Your Ledgerly subscription — Refunds\n\n- Yearly",
        2.2,
    ),
]


class FakeModel:
    """Stands in for the chat deployment: records calls, returns canned text."""

    def __init__(self, text: str = "Pro costs 15 USD per month [1].") -> None:
        self.text = text
        self.calls: list[tuple[list[dict[str, str]], int, str]] = []

    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        self.calls.append((messages, max_completion_tokens, reasoning_effort))
        return Completion(self.text, "fake-chat", prompt_tokens=900, completion_tokens=40)


class BlockingModel:
    """A content check refused the request (the gateway's, or the model's)."""

    def __init__(self, source: str = "gateway") -> None:
        self.source = source

    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        raise ContentBlocked(self.source)


class FailingModel:
    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        raise RuntimeError("upstream said: secret question text")


class FakeRetriever:
    def __init__(self, hits: list[Hit] | None = None, index: str = "ledgerly-docs-test") -> None:
        self.hits = HITS if hits is None else hits
        self.index = index
        self.questions: list[tuple[str, int]] = []

    def retrieve(self, question: str, top_k: int) -> Retrieval:
        self.questions.append((question, top_k))
        return Retrieval(self.hits[:top_k], embedding_tokens=12)


class FakeEmbedder:
    def __init__(self, model: str = "text-embedding-3-small", dimensions: int = 4) -> None:
        self.model = model
        self.dimensions = dimensions
        self.batches: list[list[str]] = []

    def embed(self, texts: list[str]) -> Embeddings:
        self.batches.append(texts)
        return Embeddings([[0.1] * self.dimensions for _ in texts], self.model, len(texts) * 10)


class FakeStore:
    """An in-memory search service."""

    def __init__(self) -> None:
        self.indexes: dict[str, dict[str, dict[str, Any]]] = {}
        self.visible_after = 0  # count() calls before uploads become visible
        self._count_calls = 0

    def exists(self, name: str) -> bool:
        return name in self.indexes

    def create(self, name: str, dimensions: int) -> None:
        assert name not in self.indexes
        self.indexes[name] = {}

    def upload(self, name: str, documents: list[dict[str, Any]]) -> None:
        for doc in documents:
            self.indexes[name][doc["id"]] = doc

    def count(self, name: str) -> int:
        self._count_calls += 1
        if self._count_calls <= self.visible_after:
            return 0
        return len(self.indexes[name])

    def names(self) -> list[str]:
        return list(self.indexes)

    def delete(self, name: str) -> None:
        del self.indexes[name]

    def get_chunks(self, name: str, ids: Iterable[str]) -> dict[str, Hit]:
        docs = self.indexes[name]
        return {i: Hit(i, docs[i]["section"], docs[i]["content"], 0.0) for i in ids}


@pytest.fixture
def fake_model() -> FakeModel:
    return FakeModel()


@pytest.fixture
def retriever() -> FakeRetriever:
    return FakeRetriever()


@pytest.fixture
def assistant(fake_model: FakeModel, retriever: FakeRetriever) -> Assistant:
    return Assistant.from_files(fake_model, retriever, top_k=5)


@pytest.fixture
def refusal() -> str:
    return REFUSAL
