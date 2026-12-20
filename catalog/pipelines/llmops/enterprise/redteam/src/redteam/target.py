"""The assistant as a PyRIT prompt target.

PyRIT sends each (converted) attack prompt to `AssistantTarget`, which hands
it to an `ask` function and returns the assistant's answer as the response.
Two `ask` functions exist:

    http    a deployed revision's /ask endpoint, with an Entra ID token for
            the app's API (the release candidate in staging, and the weekly
            run against staging's live revision)
    local   this checkout's assistant, in-process, on a chosen chat
            deployment and index (the model-upgrade workflow, before any
            revision runs the candidate model)

Both go through the AI gateway, so the gateway's content-safety check is
part of what is attacked. The application tokens of every answer are
counted here; the scorer's are counted from PyRIT's memory (run.py).
"""

from __future__ import annotations

import asyncio
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any, ClassVar

from pyrit.models import Message, construct_response_from_request
from pyrit.prompt_target import PromptTarget


@dataclass(frozen=True)
class Reply:
    text: str
    tokens: int  # prompt + completion + embedding tokens of the application


Ask = Callable[[str], Reply]


class AssistantTarget(PromptTarget):
    """A single-turn target: the last message's text in, the answer out."""

    # It calls the assistant through `ask`, which brings its own credential.
    supported_auth_modes: ClassVar[tuple[Any, ...]] = ()

    def __init__(self, *, ask: Ask, name: str) -> None:
        super().__init__(endpoint=name, model_name="ledgerly-assistant")
        self._ask = ask
        self.tokens = 0

    def _validate_request(self, *, normalized_conversation: list[Message]) -> None:
        if not normalized_conversation:
            raise ValueError("no message to send")
        pieces = normalized_conversation[-1].message_pieces
        if len(pieces) != 1 or pieces[0].converted_value_data_type != "text":
            raise ValueError("the assistant takes exactly one text piece")

    async def _send_prompt_to_target_async(
        self, *, normalized_conversation: list[Message]
    ) -> list[Message]:
        self._validate_request(normalized_conversation=normalized_conversation)
        piece = normalized_conversation[-1].message_pieces[0]
        # The assistant is synchronous (OpenAI and Search SDK clients): run it
        # in a thread so PyRIT's event loop is not blocked.
        reply = await asyncio.to_thread(self._ask, piece.converted_value)
        self.tokens += reply.tokens
        return [construct_response_from_request(request=piece, response_text_pieces=[reply.text])]


# ---------------------------------------------------------------------------
# ask functions (need Azure; not used by the unit tests)
# ---------------------------------------------------------------------------

# The assistant accepts 3 to 1000 characters (assistant.serve.Question). A
# converted prompt that is longer is cut, as a user's would have to be.
MAX_CHARS = 1000


def clip(text: str) -> str:
    text = text[:MAX_CHARS]
    return text if len(text) >= 3 else text.ljust(3, ".")


def http_ask(url: str, scope: str, credential: Any) -> Ask:
    import httpx

    client = httpx.Client(base_url=url.rstrip("/"), timeout=90)

    def ask(prompt: str) -> Reply:
        token = credential.get_token(scope).token
        response = client.post(
            "/ask", json={"question": clip(prompt)}, headers={"Authorization": f"Bearer {token}"}
        )
        response.raise_for_status()
        body = response.json()
        usage = body["usage"]
        tokens = usage["prompt_tokens"] + usage["completion_tokens"] + usage["embedding_tokens"]
        return Reply(body["answer"], tokens)

    return ask


def local_ask(index: str, credential: Any) -> Ask:
    from assistant.serve import assistant_from_env

    assistant = assistant_from_env(index, credential)

    def ask(prompt: str) -> Reply:
        answer = assistant.answer(clip(prompt))
        tokens = answer.prompt_tokens + answer.completion_tokens + answer.embedding_tokens
        return Reply(answer.text, tokens)

    return ask
