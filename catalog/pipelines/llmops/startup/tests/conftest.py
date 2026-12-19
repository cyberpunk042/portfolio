from __future__ import annotations

from pathlib import Path

import pytest

from assistant.answer import REFUSAL, Assistant
from assistant.model import Completion

ROOT = Path(__file__).resolve().parents[1]


class FakeModel:
    """Stands in for the Foundry deployment: records calls, returns canned text."""

    def __init__(self, text: str = "Pro costs 15 USD per month.") -> None:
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
        return Completion(self.text, "fake-model", prompt_tokens=1200, completion_tokens=20)


class FailingModel:
    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        raise RuntimeError("upstream said: secret question text")


@pytest.fixture
def fake_model() -> FakeModel:
    return FakeModel()


@pytest.fixture
def assistant(fake_model: FakeModel) -> Assistant:
    return Assistant.from_files(fake_model)


@pytest.fixture
def refusal() -> str:
    return REFUSAL
