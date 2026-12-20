"""The index pipeline: name, build and prune versioned search indexes.

    python -m assistant.indexer name
    python -m assistant.indexer build --index NAME
    python -m assistant.indexer prune --keep NAME [--keep NAME ...]

name    prints the content-addressed name of the index this checkout needs
        (assistant.config): the same files always give the same name
build   creates that index if it does not exist: chunk knowledge/, embed the
        chunks through the gateway, upload, and check every chunk arrived.
        An existing index is never modified; it is checked, and reused
build refuses if the embedding deployment serves another model than
        index/config.yaml names: vectors of two models are not comparable
prune   deletes the indexes of this prefix that are not kept. The release
        job keeps the index of every active revision, so a rollback always
        finds its index

Retrieval is evaluated by `python -m assistant.evaluate retrieval`, between
build and use. Nothing here switches traffic: the release job pins the index
on the new revision (SEARCH_INDEX), so the revision serving users today keeps
the index it was tested with until the new one is promoted.
"""

from __future__ import annotations

import argparse
import os
import sys
import time
from collections.abc import Callable

from assistant.chunking import Chunk, chunk_knowledge
from assistant.config import (
    DEFAULT_CONFIG,
    DEFAULT_KNOWLEDGE,
    IndexConfig,
    index_name,
    load_index_config,
)
from assistant.model import Embedder
from assistant.search import IndexStore, to_document

BATCH = 16


class IndexBuildError(RuntimeError):
    """The index could not be built, or an existing one is incomplete."""


def build(
    store: IndexStore,
    embedder: Embedder,
    name: str,
    chunks: list[Chunk],
    config: IndexConfig,
    *,
    wait: Callable[[float], None] = time.sleep,
    attempts: int = 30,
) -> str:
    """Build `name` if it is missing. Returns "built" or "exists"."""
    if store.exists(name):
        count = store.count(name)
        if count != len(chunks):
            raise IndexBuildError(
                f"{name} exists with {count} documents, not {len(chunks)}: a build was "
                "interrupted. Delete it (prune) and run the build again"
            )
        return "exists"

    vectors: list[list[float]] = []
    for start in range(0, len(chunks), BATCH):
        batch = chunks[start : start + BATCH]
        result = embedder.embed([c.content for c in batch])
        if not result.model.startswith(config.embedding_model):
            raise IndexBuildError(
                f"the embedding deployment serves {result.model!r}, but index/config.yaml "
                f"names {config.embedding_model!r}"
            )
        vectors.extend(result.vectors)

    store.create(name, config.dimensions)
    documents = [to_document(c, v) for c, v in zip(chunks, vectors, strict=True)]
    for start in range(0, len(documents), 100):
        store.upload(name, documents[start : start + 100])

    # Indexing is asynchronous: wait until every document is searchable.
    for _ in range(attempts):
        if store.count(name) == len(chunks):
            return "built"
        wait(2.0)
    raise IndexBuildError(f"{name}: {store.count(name)} of {len(chunks)} documents after waiting")


def prune(store: IndexStore, prefix: str, keep: set[str]) -> list[str]:
    """Delete this prefix's indexes that are not in `keep`. Returns the deleted names."""
    if not keep:
        raise ValueError("refusing to prune with nothing to keep")
    deleted = []
    for name in sorted(store.names()):
        if name.startswith(prefix + "-") and name not in keep:
            store.delete(name)
            deleted.append(name)
    return deleted


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Build and prune versioned search indexes")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("name")
    build_p = sub.add_parser("build")
    build_p.add_argument("--index", required=True)
    prune_p = sub.add_parser("prune")
    prune_p.add_argument("--keep", action="append", required=True)
    args = parser.parse_args(argv)

    config = load_index_config()
    expected = index_name(DEFAULT_CONFIG, DEFAULT_KNOWLEDGE)
    if args.command == "name":
        sys.stdout.write(expected + "\n")
        return 0

    from azure.identity import DefaultAzureCredential

    from assistant.model import GatewayEmbedder
    from assistant.search import AzureIndexStore

    credential = DefaultAzureCredential()
    store = AzureIndexStore(os.environ["SEARCH_ENDPOINT"], credential)
    if args.command == "build":
        if args.index != expected:
            parser.error(f"this checkout's index is {expected}, not {args.index}")
        embedder = GatewayEmbedder(
            os.environ["GATEWAY_URL"],
            os.environ["EMBEDDING_DEPLOYMENT"],
            config.dimensions,
            credential,
            max_retries=5,
        )
        chunks = chunk_knowledge(DEFAULT_KNOWLEDGE, config.max_chars)
        outcome = build(store, embedder, args.index, chunks, config)
        sys.stdout.write(f"{args.index}: {outcome} ({len(chunks)} chunks)\n")
        return 0

    for name in prune(store, config.name_prefix, set(args.keep)):
        sys.stdout.write(f"deleted {name}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
