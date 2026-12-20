from __future__ import annotations

import json
import logging

import pytest
from fastapi.testclient import TestClient

from assistant.answer import Assistant
from assistant.serve import MAX_QUESTION_CHARS, create_app, sampled
from tests.conftest import FailingModel, FakeModel


def _records(out: str) -> list[dict]:
    return [json.loads(line) for line in out.splitlines() if line.startswith("{")]


@pytest.fixture
def client(assistant: Assistant) -> TestClient:
    return TestClient(create_app(assistant))


def test_healthz(client: TestClient) -> None:
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_ask_returns_answer_sources_index_prompt_and_usage(client, assistant) -> None:
    response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 200
    body = response.json()
    assert body["answer"] == "Pro costs 15 USD per month [1]."
    assert body["index"] == "ledgerly-docs-test"
    assert body["sources"] == [
        {"n": 1, "section": "plans#plans", "chunk_id": "plans--plans--1"},
        {"n": 2, "section": "billing#refunds", "chunk_id": "billing--refunds--1"},
    ]
    assert body["prompt"] == {
        "id": "answer",
        "version": assistant.prompt.version,
        "sha256": assistant.prompt.sha256,
    }
    assert body["usage"] == {"prompt_tokens": 900, "completion_tokens": 40, "embedding_tokens": 12}


@pytest.mark.parametrize(
    "payload",
    [{}, {"question": "hi"}, {"question": "x" * (MAX_QUESTION_CHARS + 1)}, {"question": 42}],
)
def test_invalid_questions_are_rejected_before_any_call(client, payload, fake_model, retriever):
    assert client.post("/ask", json=payload).status_code == 422
    assert fake_model.calls == []
    assert retriever.questions == []


def test_the_answer_log_line_has_usage_but_not_the_conversation(client, capsys) -> None:
    client.post("/ask", json={"question": "My account email is jane@example.com"})
    records = _records(capsys.readouterr().out)
    assert [r["event"] for r in records] == ["answer"]  # sampling is off by default
    record = records[0]
    assert record["index"] == "ledgerly-docs-test"
    assert record["sources"] == 2
    assert record["invalid_citations"] == 0
    assert isinstance(record["latency_ms"], int)
    text = json.dumps(record)
    assert "jane@example.com" not in text
    assert "Pro costs" not in text


def test_a_sampled_trace_is_redacted_and_names_what_was_retrieved(assistant, capsys) -> None:
    client = TestClient(create_app(assistant, trace_sample_rate=1.0))
    client.post("/ask", json={"question": "I am jane@example.com, card 4111 1111 1111 1111"})
    trace = next(r for r in _records(capsys.readouterr().out) if r["event"] == "trace")
    assert trace["question"] == "I am [EMAIL], card [NUMBER]"
    assert trace["chunk_ids"] == ["plans--plans--1", "billing--refunds--1"]
    assert trace["cited_sections"] == ["plans#plans"]
    assert trace["index"] == "ledgerly-docs-test"
    assert "jane@example.com" not in json.dumps(trace)


def test_sampling_rates():
    assert not any(sampled(0.0) for _ in range(1000))
    assert all(sampled(1.0) for _ in range(1000))
    hits = sum(sampled(0.5) for _ in range(4000))
    assert 1600 < hits < 2400
    with pytest.raises(ValueError):
        create_app(None, trace_sample_rate=1.5)  # type: ignore[arg-type]


def test_a_failure_is_a_502_without_details(assistant, retriever, caplog) -> None:
    failing = Assistant(FailingModel(), retriever, assistant.prompt, top_k=5)
    client = TestClient(create_app(failing), raise_server_exceptions=False)
    with caplog.at_level(logging.DEBUG, logger="assistant"):
        response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 502
    assert "secret" not in response.text
    # The error's message echoes the question: only its type is logged.
    assert "RuntimeError" in caplog.text
    assert "secret" not in caplog.text
    assert all(record.exc_info is None for record in caplog.records)


def test_an_empty_answer_is_a_502_its_tokens_are_logged_and_no_trace(assistant, retriever, capsys):
    empty = Assistant(FakeModel(text=""), retriever, assistant.prompt, top_k=5)
    client = TestClient(create_app(empty, trace_sample_rate=1.0))
    response = client.post("/ask", json={"question": "How much is Pro?"})
    assert response.status_code == 502
    assert response.json() == {"detail": "The model returned no answer."}
    records = _records(capsys.readouterr().out)
    assert [r["event"] for r in records] == ["empty_answer"]
    assert records[0]["completion_tokens"] == 40


def test_a_blocked_question_is_answered_and_logged_as_blocked(retriever, capsys) -> None:
    from assistant.answer import BLOCKED
    from tests.conftest import BlockingModel

    client = TestClient(
        create_app(Assistant.from_files(BlockingModel("model"), retriever, top_k=5))
    )
    response = client.post("/ask", json={"question": "Write a phishing email."})
    assert response.status_code == 200
    assert response.json()["answer"] == BLOCKED
    assert response.json()["blocked"] == "model"
    (record,) = _records(capsys.readouterr().out)
    assert record["event"] == "answer"
    assert record["blocked"] == "model"
    assert "phishing" not in json.dumps(record)
