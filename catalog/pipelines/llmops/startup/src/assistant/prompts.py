"""Prompt files: load, validate and render.

A prompt is a reviewed file in prompts/, not a string in code. Its id and
version travel with every answer and every evaluation, and its SHA-256 proves
which exact wording produced them, even if someone forgot to bump the version.
"""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from pathlib import Path

import yaml

PLACEHOLDERS = ("{{handbook}}", "{{question}}")
# The values the chat completions API accepts. Which ones a model supports
# depends on the model: the evaluation gate is where a wrong one shows up.
REASONING_EFFORTS = ("none", "minimal", "low", "medium", "high")
_ID = re.compile(r"^[a-z][a-z0-9-]{0,40}$")


class PromptError(ValueError):
    """A prompt file that does not follow the contract in prompts/answer.yaml."""


@dataclass(frozen=True)
class Prompt:
    id: str
    version: int
    system: str
    user: str
    max_completion_tokens: int
    reasoning_effort: str
    sha256: str

    def render(self, handbook: str, question: str) -> list[dict[str, str]]:
        """Chat messages for one question.

        The handbook is substituted first and the question last, so a question
        that contains "{{handbook}}" is never expanded.
        """
        user = self.user.replace("{{handbook}}", handbook).replace("{{question}}", question)
        return [
            {"role": "system", "content": self.system},
            {"role": "user", "content": user},
        ]


def load_prompt(path: Path) -> Prompt:
    raw = path.read_bytes()
    data = yaml.safe_load(raw)
    if not isinstance(data, dict):
        raise PromptError(f"{path}: expected a mapping")

    expected = {"id", "version", "system", "user", "max_completion_tokens", "reasoning_effort"}
    if set(data) != expected:
        raise PromptError(f"{path}: keys must be exactly {sorted(expected)}, got {sorted(data)}")

    prompt_id, version = data["id"], data["version"]
    if not isinstance(prompt_id, str) or not _ID.match(prompt_id):
        raise PromptError(f"{path}: id must be lowercase letters, digits and dashes")
    if not isinstance(version, int) or isinstance(version, bool) or version < 1:
        raise PromptError(f"{path}: version must be a positive integer")

    tokens = data["max_completion_tokens"]
    if not isinstance(tokens, int) or isinstance(tokens, bool) or not 16 <= tokens <= 4096:
        raise PromptError(f"{path}: max_completion_tokens must be an integer in [16, 4096]")

    effort = data["reasoning_effort"]
    if effort not in REASONING_EFFORTS:
        raise PromptError(f"{path}: reasoning_effort must be one of {list(REASONING_EFFORTS)}")

    system, user = data["system"], data["user"]
    if not isinstance(system, str) or not system.strip():
        raise PromptError(f"{path}: system must be non-empty text")
    if not isinstance(user, str):
        raise PromptError(f"{path}: user must be text")
    for placeholder in PLACEHOLDERS:
        if user.count(placeholder) != 1:
            raise PromptError(f"{path}: user must contain {placeholder} exactly once")
        if placeholder in system:
            raise PromptError(f"{path}: {placeholder} belongs in user, not system")

    return Prompt(
        id=prompt_id,
        version=version,
        system=system,
        user=user,
        max_completion_tokens=tokens,
        reasoning_effort=effort,
        sha256=hashlib.sha256(raw).hexdigest(),
    )
