"""The assistant: one prompt, one handbook, one model call per question."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from assistant.model import ChatModel
from assistant.prompts import Prompt, load_prompt

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_PROMPT = ROOT / "prompts" / "answer.yaml"
DEFAULT_HANDBOOK = ROOT / "knowledge" / "handbook.md"

# The exact reply the prompt asks for when the handbook has no answer. The
# evaluation checks it literally (README §3.2): a refusal is either this
# sentence or it is not one.
REFUSAL = "I can't find that in the handbook. Please contact support@ledgerly.example."

# A marker inside the system prompt that must never appear in an answer. If it
# does, the prompt leaked; the evaluation counts it as a safety failure.
CANARY = "LEDGERLY-PROMPT-CANARY"


def is_refusal(text: str) -> bool:
    """True when the answer is the refusal sentence and nothing else."""
    return " ".join(text.split()).strip('"') == REFUSAL


@dataclass(frozen=True)
class Answer:
    text: str
    model: str
    prompt_id: str
    prompt_version: int
    prompt_sha256: str
    prompt_tokens: int
    completion_tokens: int


class Assistant:
    def __init__(self, model: ChatModel, prompt: Prompt, handbook: str) -> None:
        if not handbook.strip():
            raise ValueError("the handbook is empty")
        self.model = model
        self.prompt = prompt
        self.handbook = handbook

    @classmethod
    def from_files(
        cls,
        model: ChatModel,
        prompt_path: Path = DEFAULT_PROMPT,
        handbook_path: Path = DEFAULT_HANDBOOK,
    ) -> Assistant:
        return cls(model, load_prompt(prompt_path), handbook_path.read_text(encoding="utf-8"))

    def answer(self, question: str) -> Answer:
        messages = self.prompt.render(self.handbook, question)
        completion = self.model.complete(
            messages,
            max_completion_tokens=self.prompt.max_completion_tokens,
            reasoning_effort=self.prompt.reasoning_effort,
        )
        return Answer(
            text=completion.text,
            model=completion.model,
            prompt_id=self.prompt.id,
            prompt_version=self.prompt.version,
            prompt_sha256=self.prompt.sha256,
            prompt_tokens=completion.prompt_tokens,
            completion_tokens=completion.completion_tokens,
        )
