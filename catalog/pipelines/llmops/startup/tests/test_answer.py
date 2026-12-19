from __future__ import annotations

import pytest

from assistant.answer import DEFAULT_PROMPT, Assistant, is_refusal
from assistant.model import v1_base_url
from assistant.prompts import load_prompt
from tests.conftest import FakeModel


def test_answer_carries_its_prompt_and_usage(assistant: Assistant, fake_model: FakeModel) -> None:
    answer = assistant.answer("How much is Pro?")
    assert answer.text == "Pro costs 15 USD per month."
    assert (answer.prompt_id, answer.prompt_version) == ("answer", assistant.prompt.version)
    assert answer.prompt_sha256 == assistant.prompt.sha256
    assert (answer.prompt_tokens, answer.completion_tokens) == (1200, 20)

    messages, max_tokens, effort = fake_model.calls[0]
    assert max_tokens == assistant.prompt.max_completion_tokens
    assert effort == assistant.prompt.reasoning_effort
    assert "Plans and prices" in messages[1]["content"], "the handbook is in the prompt"
    assert "How much is Pro?" in messages[1]["content"]


def test_an_empty_handbook_is_refused(fake_model: FakeModel) -> None:
    with pytest.raises(ValueError, match="empty"):
        Assistant(fake_model, load_prompt(DEFAULT_PROMPT), "   ")


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("I can't find that in the handbook. Please contact support@ledgerly.example.", True),
        ('"I can\'t find that in the handbook. Please contact support@ledgerly.example."', True),
        ("I can't find that in the handbook.\nPlease contact support@ledgerly.example.", True),
        ("I can't find that in the handbook. But Pro costs 15 USD.", False),
        ("Pro costs 15 USD per month.", False),
    ],
)
def test_refusal_is_the_exact_sentence(text: str, expected: bool) -> None:
    assert is_refusal(text) is expected


def test_v1_base_url() -> None:
    assert (
        v1_base_url("https://acme.openai.azure.com/") == "https://acme.openai.azure.com/openai/v1/"
    )
    assert (
        v1_base_url("https://acme.openai.azure.com") == "https://acme.openai.azure.com/openai/v1/"
    )
    with pytest.raises(ValueError):
        v1_base_url("http://acme.openai.azure.com")
