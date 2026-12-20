"""How a content-safety refusal is recognised, from the error body only."""

from __future__ import annotations

import httpx
import pytest
from openai import BadRequestError

from assistant.model import GATEWAY_BLOCK_CODE, ContentBlocked, GatewayChatModel, blocked_source


def test_the_gateways_refusal_is_told_apart_from_the_models():
    gateway = {"code": "content_filter", "innererror": {"code": GATEWAY_BLOCK_CODE}}
    model = {"code": "content_filter", "innererror": {"code": "ResponsibleAIPolicyViolation"}}
    assert blocked_source(gateway) == "gateway"
    assert blocked_source(model) == "model"
    assert blocked_source({"code": "content_filter"}) == "model"


@pytest.mark.parametrize("body", [None, "text", {}, {"code": "invalid_request"}])
def test_any_other_error_is_not_a_block(body):
    assert blocked_source(body) is None


def _model_answering(status: int, payload: dict) -> GatewayChatModel:
    """The real client, on a transport that returns a canned response."""
    from openai import OpenAI

    model = GatewayChatModel.__new__(GatewayChatModel)
    model._deployment = "chat"
    model._client = OpenAI(
        base_url="https://gateway.example/llm/openai/v1/",
        api_key="token",
        max_retries=0,
        http_client=httpx.Client(
            transport=httpx.MockTransport(lambda request: httpx.Response(status, json=payload))
        ),
    )
    return model


def test_a_400_content_filter_from_the_gateway_raises_content_blocked():
    model = _model_answering(
        400,
        {
            "error": {
                "code": "content_filter",
                "message": "Blocked by the gateway's content safety check.",
                "innererror": {"code": GATEWAY_BLOCK_CODE},
            }
        },
    )
    with pytest.raises(ContentBlocked) as caught:
        model.complete(
            [{"role": "user", "content": "q"}], max_completion_tokens=5, reasoning_effort="low"
        )
    assert caught.value.source == "gateway"


def test_any_other_400_is_raised_unchanged():
    model = _model_answering(400, {"error": {"code": "invalid_request", "message": "bad"}})
    with pytest.raises(BadRequestError):
        model.complete(
            [{"role": "user", "content": "q"}], max_completion_tokens=5, reasoning_effort="low"
        )
