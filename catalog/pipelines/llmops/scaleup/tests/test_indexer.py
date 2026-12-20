from __future__ import annotations

import pytest

from assistant.chunking import chunk_knowledge
from assistant.config import DEFAULT_KNOWLEDGE, IndexConfig, load_index_config
from assistant.indexer import IndexBuildError, build, prune
from tests.conftest import FakeEmbedder, FakeStore

NAME = "ledgerly-docs-abc123abc123"


@pytest.fixture
def config() -> IndexConfig:
    real = load_index_config()
    return IndexConfig(real.name_prefix, real.max_chars, real.embedding_model, 4, 5, 50)


@pytest.fixture
def chunks(config):
    return chunk_knowledge(DEFAULT_KNOWLEDGE, config.max_chars)


def test_a_missing_index_is_built_completely(config, chunks):
    store, embedder = FakeStore(), FakeEmbedder()
    assert build(store, embedder, NAME, chunks, config, wait=lambda _: None) == "built"
    assert set(store.indexes[NAME]) == {c.id for c in chunks}
    assert all(len(b) <= 16 for b in embedder.batches)
    doc = store.indexes[NAME][chunks[0].id]
    assert doc["section"] == chunks[0].section and len(doc["content_vector"]) == 4


def test_an_existing_complete_index_is_reused_untouched(config, chunks):
    store, embedder = FakeStore(), FakeEmbedder()
    build(store, embedder, NAME, chunks, config, wait=lambda _: None)
    embedder.batches.clear()
    assert build(store, embedder, NAME, chunks, config) == "exists"
    assert embedder.batches == []


def test_an_existing_incomplete_index_is_an_error(config, chunks):
    store = FakeStore()
    store.create(NAME, 4)
    with pytest.raises(IndexBuildError, match="interrupted"):
        build(store, FakeEmbedder(), NAME, chunks, config)


def test_another_embedding_model_is_refused_before_anything_is_created(config, chunks):
    store = FakeStore()
    with pytest.raises(IndexBuildError, match="serves 'text-embedding-3-large'"):
        build(store, FakeEmbedder(model="text-embedding-3-large"), NAME, chunks, config)
    assert store.indexes == {}


def test_the_build_waits_until_every_document_is_searchable(config, chunks):
    store, waits = FakeStore(), []
    store.visible_after = 3
    build(store, FakeEmbedder(), NAME, chunks, config, wait=waits.append)
    assert len(waits) == 3
    stuck = FakeStore()
    stuck.visible_after = 10**6
    with pytest.raises(IndexBuildError, match="after waiting"):
        build(stuck, FakeEmbedder(), NAME, chunks, config, wait=lambda _: None, attempts=3)


def test_prune_keeps_what_it_is_told_and_ignores_other_prefixes():
    store = FakeStore()
    for name in ("ledgerly-docs-a", "ledgerly-docs-b", "ledgerly-docs-c", "other-index"):
        store.create(name, 4)
    deleted = prune(store, "ledgerly-docs", {"ledgerly-docs-b"})
    assert deleted == ["ledgerly-docs-a", "ledgerly-docs-c"]
    assert sorted(store.names()) == ["ledgerly-docs-b", "other-index"]
    with pytest.raises(ValueError):
        prune(store, "ledgerly-docs", set())
