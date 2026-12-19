from __future__ import annotations

import json
import logging

import pytest
from fastapi.testclient import TestClient

from assistant.answer import Assistant
from assistant.serve import MAX_QUESTION_CHARS, create_app
from tests.conftest import FailingModel, FakeModel


@pytest.fixture
def client(assistant: Assistant) -> TestClient:
    return TestClient(create_app(assistant))


def test_healthz(client: TestClient) -> None:
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_ask_returns_the_answer_its_prompt_and_usage(
    client: TestClient, assistant: Assistant
) -> None:
    response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 200
    body = response.json()
    assert body["answer"] == "Pro costs 15 USD per month."
    assert body["prompt"] == {
        "id": "answer",
        "version": assistant.prompt.version,
        "sha256": assistant.prompt.sha256,
    }
    assert body["usage"] == {"prompt_tokens": 1200, "completion_tokens": 20}


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"question": "hi"},
        {"question": "x" * (MAX_QUESTION_CHARS + 1)},
        {"question": 42},
    ],
)
def test_invalid_questions_are_rejected_before_the_model(
    client: TestClient, payload: dict[str, object], fake_model
) -> None:
    assert client.post("/ask", json=payload).status_code == 422
    assert fake_model.calls == []


def test_the_log_line_has_usage_but_not_the_conversation(
    client: TestClient, capsys: pytest.CaptureFixture[str]
) -> None:
    client.post("/ask", json={"question": "My account email is jane@example.com"})
    lines = [line for line in capsys.readouterr().out.splitlines() if line.startswith("{")]
    record = json.loads(lines[-1])
    assert record["event"] == "answer"
    assert record["prompt_id"] == "answer"
    assert record["prompt_tokens"] == 1200
    assert isinstance(record["latency_ms"], int)
    text = json.dumps(record)
    assert "jane@example.com" not in text
    assert "Pro costs" not in text


def test_a_model_failure_is_a_502_without_details(
    assistant: Assistant, caplog: pytest.LogCaptureFixture
) -> None:
    failing = Assistant(FailingModel(), assistant.prompt, assistant.handbook)
    client = TestClient(create_app(failing), raise_server_exceptions=False)
    with caplog.at_level(logging.DEBUG, logger="assistant"):
        response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 502
    assert "secret" not in response.text
    # The error's message echoes the question: only its type is logged.
    assert "RuntimeError" in caplog.text
    assert "secret" not in caplog.text
    assert all(record.exc_info is None for record in caplog.records)


def test_an_empty_answer_is_a_502_and_its_tokens_are_logged(
    assistant: Assistant, capsys: pytest.CaptureFixture[str]
) -> None:
    empty = Assistant(FakeModel(text=""), assistant.prompt, assistant.handbook)
    client = TestClient(create_app(empty))
    response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 502
    assert response.json() == {"detail": "The model returned no answer."}
    record = json.loads(capsys.readouterr().out.strip().splitlines()[-1])
    assert record["event"] == "empty_answer"
    assert record["completion_tokens"] == 20
