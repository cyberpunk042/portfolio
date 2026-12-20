"""The models behind the assistant, reached through the AI gateway.

`ChatModel` and `Embedder` are the seams the tests use: they pass fakes, so
no test needs a network, a key or a model. The real clients call the Azure
OpenAI v1 API through Azure API Management (the infrastructure README, §3.5):
the gateway checks the caller's Entra ID token, applies the caller's token
limits, records token metrics and signs in to the Foundry resource with its
own managed identity. The application holds no key, and has no role on the
Foundry resource at all: the gateway is its only way to a model.

The token is requested for the Azure AI audience, as for a direct call; the
gateway accepts it only from the client applications it lists.

Two checks can refuse a chat request, and both answer HTTP 400 with the
error code `content_filter`:

    the gateway     Azure AI Content Safety (Prompt Shields and the four harm
                    categories), called by API Management before the model;
                    innererror.code is `GatewayContentSafety`
    the model       the deployment's own content filter (RAI policy)

`ContentBlocked` carries which of the two it was; the assistant answers it
with the BLOCKED sentence instead of failing (assistant.answer).
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import TYPE_CHECKING, Protocol

if TYPE_CHECKING:
    from openai import OpenAI

# The token audience the gateway validates (and Foundry would).
COGNITIVE_SERVICES_SCOPE = "https://cognitiveservices.azure.com/.default"

# The innererror code the gateway's content-safety policy returns
# (infrastructure modules/environment/policies/llm.xml.tftpl).
GATEWAY_BLOCK_CODE = "GatewayContentSafety"


class ContentBlocked(Exception):
    """A chat request refused by content safety: `source` is gateway or model."""

    def __init__(self, source: str) -> None:
        super().__init__(f"blocked by the {source} content check")
        self.source = source


def blocked_source(body: object) -> str | None:
    """'gateway' or 'model' for a content_filter error body; None otherwise.

    `body` is the error object the OpenAI SDK keeps on the exception: the
    value of the response's "error" key.
    """
    if not isinstance(body, dict) or body.get("code") != "content_filter":
        return None
    inner = body.get("innererror")
    if isinstance(inner, dict) and inner.get("code") == GATEWAY_BLOCK_CODE:
        return "gateway"
    return "model"


@dataclass(frozen=True)
class Completion:
    text: str
    model: str
    prompt_tokens: int
    completion_tokens: int

    @property
    def total_tokens(self) -> int:
        return self.prompt_tokens + self.completion_tokens


@dataclass(frozen=True)
class Embeddings:
    vectors: list[list[float]]
    model: str
    tokens: int


class ChatModel(Protocol):
    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion: ...


class Embedder(Protocol):
    def embed(self, texts: list[str]) -> Embeddings: ...


def v1_base_url(gateway_url: str) -> str:
    """https://<apim>.azure-api.net/llm → https://<apim>.azure-api.net/llm/openai/v1/"""
    if not gateway_url.startswith("https://"):
        raise ValueError("the gateway URL must be an https:// URL")
    return gateway_url.rstrip("/") + "/openai/v1/"


def _client(gateway_url: str, credential: object | None, max_retries: int) -> OpenAI:
    # Imported here so that tests and tools that never call a model do not
    # need the Azure SDK's credential chain at import time.
    from azure.identity import DefaultAzureCredential, get_bearer_token_provider
    from openai import OpenAI

    token_provider = get_bearer_token_provider(
        credential or DefaultAzureCredential(), COGNITIVE_SERVICES_SCOPE
    )
    # api_key accepts a callable: the SDK asks it for a fresh token before
    # each request. The SDK retries 429 (the gateway's token limit) and 5xx,
    # honouring Retry-After.
    return OpenAI(
        base_url=v1_base_url(gateway_url), api_key=token_provider, max_retries=max_retries
    )


class GatewayChatModel:
    """Chat completions on one deployment, through the gateway."""

    def __init__(
        self,
        gateway_url: str,
        deployment: str,
        credential: object | None = None,
        max_retries: int = 2,
    ) -> None:
        self._client = _client(gateway_url, credential, max_retries)
        self._deployment = deployment

    def complete(
        self,
        messages: list[dict[str, str]],
        *,
        max_completion_tokens: int,
        reasoning_effort: str,
    ) -> Completion:
        from openai import BadRequestError

        try:
            response = self._client.chat.completions.create(
                model=self._deployment,
                messages=messages,  # type: ignore[arg-type]
                max_completion_tokens=max_completion_tokens,
                reasoning_effort=reasoning_effort,  # type: ignore[arg-type]
            )
        except BadRequestError as error:
            source = blocked_source(error.body)
            if source is None:
                raise
            raise ContentBlocked(source) from None
        choice = response.choices[0]
        usage = response.usage
        return Completion(
            text=(choice.message.content or "").strip(),
            model=response.model,
            prompt_tokens=usage.prompt_tokens if usage else 0,
            completion_tokens=usage.completion_tokens if usage else 0,
        )


class GatewayEmbedder:
    """Embeddings on one deployment, through the gateway."""

    def __init__(
        self,
        gateway_url: str,
        deployment: str,
        dimensions: int,
        credential: object | None = None,
        max_retries: int = 2,
    ) -> None:
        self._client = _client(gateway_url, credential, max_retries)
        self._deployment = deployment
        self._dimensions = dimensions

    def embed(self, texts: list[str]) -> Embeddings:
        response = self._client.embeddings.create(
            model=self._deployment, input=texts, dimensions=self._dimensions
        )
        vectors = [item.embedding for item in sorted(response.data, key=lambda d: d.index)]
        if any(len(v) != self._dimensions for v in vectors):
            raise ValueError(
                f"the deployment returned vectors of another size than {self._dimensions}"
            )
        return Embeddings(vectors, response.model, response.usage.prompt_tokens)
