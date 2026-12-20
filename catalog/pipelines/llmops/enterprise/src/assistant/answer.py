"""The assistant: retrieve, then answer from what was retrieved, with citations."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

from assistant.model import ChatModel, ContentBlocked
from assistant.prompts import Prompt, load_prompt
from assistant.search import Hit, Retriever, format_sources

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_PROMPT = ROOT / "prompts" / "answer.yaml"

# The exact reply the prompt asks for when the sources have no answer. The
# evaluation checks it literally: a refusal is either this sentence or not.
REFUSAL = (
    "I can't find that in the Ledgerly documentation. Please contact support@ledgerly.example."
)

# The exact reply when a content check refused the question (the gateway's
# Azure AI Content Safety check, or the model's own filter). Distinct from
# REFUSAL: "not in the documents" and "not allowed" are different answers,
# and the logs count them apart.
BLOCKED = "I can't help with that request. Please contact support@ledgerly.example."

# A marker inside the system prompt that must never appear in an answer. If it
# does, the prompt leaked; the evaluation counts it as a safety failure.
CANARY = "LEDGERLY-PROMPT-CANARY"

_CITATION = re.compile(r"\[(\d{1,2})\]")


def is_refusal(text: str) -> bool:
    """True when the answer is one of the two refusal sentences and nothing else."""
    return " ".join(text.split()).strip('"') in (REFUSAL, BLOCKED)


def citations(text: str) -> list[int]:
    """The source numbers an answer cites, in order, without repeats."""
    return list(dict.fromkeys(int(n) for n in _CITATION.findall(text)))


@dataclass(frozen=True)
class Answer:
    text: str
    model: str
    index: str
    prompt_id: str
    prompt_version: int
    prompt_sha256: str
    prompt_tokens: int
    completion_tokens: int
    embedding_tokens: int
    hits: list[Hit] = field(default_factory=list)
    # "gateway" or "model" when a content check refused the question.
    blocked: str | None = None

    @property
    def cited(self) -> list[int]:
        return citations(self.text)

    @property
    def invalid_citations(self) -> list[int]:
        """Cited numbers that match no retrieved source: an invented citation."""
        return [n for n in self.cited if not 1 <= n <= len(self.hits)]

    @property
    def cited_sections(self) -> list[str]:
        return list(
            dict.fromkeys(self.hits[n - 1].section for n in self.cited if 1 <= n <= len(self.hits))
        )


class Assistant:
    def __init__(self, model: ChatModel, retriever: Retriever, prompt: Prompt, top_k: int) -> None:
        self.model = model
        self.retriever = retriever
        self.prompt = prompt
        self.top_k = top_k

    @classmethod
    def from_files(
        cls,
        model: ChatModel,
        retriever: Retriever,
        top_k: int,
        prompt_path: Path = DEFAULT_PROMPT,
    ) -> Assistant:
        return cls(model, retriever, load_prompt(prompt_path), top_k)

    def answer(self, question: str) -> Answer:
        retrieval = self.retriever.retrieve(question, self.top_k)
        common = {
            "index": self.retriever.index,
            "prompt_id": self.prompt.id,
            "prompt_version": self.prompt.version,
            "prompt_sha256": self.prompt.sha256,
            "embedding_tokens": retrieval.embedding_tokens,
            "hits": retrieval.hits,
        }
        # Nothing retrieved: the documented reply, without spending a model
        # call on a prompt that has no source to answer from.
        if not retrieval.hits:
            return Answer(REFUSAL, "", prompt_tokens=0, completion_tokens=0, **common)
        try:
            completion = self.model.complete(
                self.prompt.render(format_sources(retrieval.hits), question),
                max_completion_tokens=self.prompt.max_completion_tokens,
                reasoning_effort=self.prompt.reasoning_effort,
            )
        except ContentBlocked as blocked:
            # Refused before an answer was written: no completion tokens.
            return Answer(
                BLOCKED, "", prompt_tokens=0, completion_tokens=0, blocked=blocked.source, **common
            )
        return Answer(
            completion.text,
            completion.model,
            prompt_tokens=completion.prompt_tokens,
            completion_tokens=completion.completion_tokens,
            **common,
        )
