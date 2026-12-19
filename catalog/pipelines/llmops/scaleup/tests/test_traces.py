from __future__ import annotations

import json

import pytest

from assistant.answer import REFUSAL
from assistant.traces import build_query, evaluate_traces, parse_traces
from tests.conftest import FakeStore
from tests.test_evaluate import judges


def test_the_query_reads_this_apps_trace_lines():
    query = build_query("ca-ledgerly-production", 100)
    assert query.lstrip().startswith("ContainerAppConsoleLogs\n")
    assert "ContainerAppName == 'ca-ledgerly-production'" in query
    assert "_CL" not in query
    assert "take 100" in query


@pytest.mark.parametrize("app", ["x' or 1==1 //", "UPPER", "", "a" * 40])
def test_the_query_refuses_anything_but_an_app_name(app):
    with pytest.raises(ValueError):
        build_query(app, 10)


def test_only_well_formed_trace_records_are_kept():
    trace = {"event": "trace", "question": "q?", "answer": "a", "index": "i", "chunk_ids": []}
    lines = [
        ("rev-1", json.dumps(trace)),
        ("rev-1", "not json"),
        ("rev-2", json.dumps({"event": "answer"})),
    ]
    assert parse_traces(lines) == [{**trace, "revision": "rev-1"}]


def _store() -> FakeStore:
    store = FakeStore()
    store.create("ledgerly-docs-a", 4)
    store.upload(
        "ledgerly-docs-a",
        [{"id": "plans--plans--1", "section": "plans#plans", "content": "Pro: 15 USD"}],
    )
    return store


def test_traces_are_scored_on_the_chunks_they_were_given():
    traces = [
        {
            "event": "trace",
            "revision": "r1",
            "question": "How much is Pro?",
            "answer": "Pro costs 15 USD [1].",
            "index": "ledgerly-docs-a",
            "chunk_ids": ["plans--plans--1"],
            "model": "m",
        },
        {
            "event": "trace",
            "revision": "r1",
            "question": "Mobile app?",
            "answer": REFUSAL,
            "index": "ledgerly-docs-a",
            "chunk_ids": ["plans--plans--1"],
            "model": "m",
        },
        {
            "event": "trace",
            "revision": "r1",
            "question": "Old?",
            "answer": "x",
            "index": "ledgerly-docs-pruned",
            "chunk_ids": ["gone"],
            "model": "m",
        },
    ]
    j = judges()
    report = evaluate_traces(traces, _store(), j)
    first, second, third = report["rows"]
    assert first["category"] == "answerable" and first["scores"]["groundedness"] == 5.0
    assert j.quality["groundedness"].calls[0]["context"] == "[1] Pro: 15 USD"
    assert second["category"] == "refused" and "scores" not in second
    assert "error" in third  # its index was pruned: counted, never silently dropped
    assert report["expected_rows"] == 3
    assert report["tokens"] == {"judge": 3000}
