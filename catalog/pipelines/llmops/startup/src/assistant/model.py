"""The chat model behind the assistant.

`ChatModel` is the seam the tests use: they pass a fake, so no test ever needs
a network, a key or a model. `FoundryChatModel` is the real one: the Azure
OpenAI v1 API of a Microsoft Foundry resource, signed in with Entra ID. The
resource has API keys switched off (`local_auth_enabled = false` in the
infrastructure), so there is no key to configure or leak.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

# The token audience for Azure OpenAI and Foundry models.
COGNITIVE_SERVICES_SCOPE = "https://cognitiveservices.azure.com/.default"


@dataclass(frozen=True)
class Completion:
    text: str
    model: str
    prompt_tokens: int
    completion_tokens: int

    @property
    def total_tokens(self) -> int:
        return self.prompt_tokens + self.completion_tokens


class ChatModel(Protocol):
    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion: ...


def v1_base_url(endpoint: str) -> str:
    """https://<name>.openai.azure.com/ → https://<name>.openai.azure.com/openai/v1/"""
    if not endpoint.startswith("https://"):
        raise ValueError("the endpoint must be an https:// URL")
    return endpoint.rstrip("/") + "/openai/v1/"


class FoundryChatModel:
    """Chat completions on a Foundry deployment, with an Entra ID token."""

    def __init__(self, endpoint: str, deployment: str, credential: object | None = None) -> None:
        # Imported here so that tests and tools that never call a model do not
        # need the Azure SDK's credential chain at import time.
        from azure.identity import DefaultAzureCredential, get_bearer_token_provider
        from openai import OpenAI

        token_provider = get_bearer_token_provider(
            credential or DefaultAzureCredential(), COGNITIVE_SERVICES_SCOPE
        )
        # api_key accepts a callable: the SDK asks it for a fresh token before
        # each request, so tokens are refreshed without restarting.
        self._client = OpenAI(base_url=v1_base_url(endpoint), api_key=token_provider)
        self._deployment = deployment

    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        # With a reasoning model, max_completion_tokens covers the hidden
        # reasoning AND the visible answer: the effort keeps the reasoning
        # short enough to leave room for the answer.
        response = self._client.chat.completions.create(
            model=self._deployment,
            messages=messages,  # type: ignore[arg-type]
            max_completion_tokens=max_completion_tokens,
            reasoning_effort=reasoning_effort,  # type: ignore[arg-type]
        )
        choice = response.choices[0]
        usage = response.usage
        return Completion(
            text=(choice.message.content or "").strip(),
            model=response.model,
            prompt_tokens=usage.prompt_tokens if usage else 0,
            completion_tokens=usage.completion_tokens if usage else 0,
        )
