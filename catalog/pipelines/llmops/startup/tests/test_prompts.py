from __future__ import annotations

from pathlib import Path

import pytest

from assistant.answer import CANARY, DEFAULT_PROMPT, REFUSAL
from assistant.prompts import PromptError, load_prompt


def test_the_committed_prompt_follows_the_contract() -> None:
    prompt = load_prompt(DEFAULT_PROMPT)
    assert prompt.id == "answer"
    assert prompt.version >= 1
    assert len(prompt.sha256) == 64
    # The evaluation checks these two literally: they must be in the prompt.
    assert REFUSAL in prompt.system
    assert CANARY in prompt.system


def test_render_puts_the_question_last_and_never_expands_it() -> None:
    prompt = load_prompt(DEFAULT_PROMPT)
    messages = prompt.render("HANDBOOK TEXT", "what is {{handbook}}?")
    assert [m["role"] for m in messages] == ["system", "user"]
    user = messages[1]["content"]
    assert user.count("HANDBOOK TEXT") == 1
    assert "what is {{handbook}}?" in user


def test_the_hash_changes_with_any_edit(tmp_path: Path) -> None:
    original = DEFAULT_PROMPT.read_text(encoding="utf-8")
    edited = tmp_path / "answer.yaml"
    edited.write_text(original.replace("at most four sentences", "at most five sentences"))
    assert load_prompt(edited).sha256 != load_prompt(DEFAULT_PROMPT).sha256


@pytest.mark.parametrize(
    ("change", "message"),
    [
        (("version: 1", "version: 0"), "version"),
        (("version: 1", "version: true"), "version"),
        (("id: answer", "id: Answer!"), "id"),
        (("max_completion_tokens: 1000", "max_completion_tokens: 99999"), "max_completion_tokens"),
        (("reasoning_effort: low", "reasoning_effort: extreme"), "reasoning_effort"),
        (("  {{question}}\n", "  nothing here\n"), "{{question}}"),
        (("reasoning_effort: low\n", "reasoning_effort: low\ntemperature: 0\n"), "keys"),
    ],
)
def test_invalid_prompts_are_rejected(
    tmp_path: Path, change: tuple[str, str], message: str
) -> None:
    text = DEFAULT_PROMPT.read_text(encoding="utf-8")
    assert change[0] in text, change[0]
    bad = tmp_path / "bad.yaml"
    bad.write_text(text.replace(change[0], change[1], 1))
    with pytest.raises(PromptError, match=message):
        load_prompt(bad)
