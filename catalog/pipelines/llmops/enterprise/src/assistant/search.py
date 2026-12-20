"""Azure AI Search: the index schema, retrieval, and the operations the index
pipeline needs.

`Retriever` and `IndexStore` are the seams the tests use. The Azure classes
sign in with Entra ID: the search service has API keys switched off
(`local_authentication_enabled = false` in the infrastructure), so the only
credentials are role assignments, Search Index Data Reader for the
application, and Search Service Contributor plus Search Index Data Contributor
for the pipeline that builds indexes.

Retrieval is hybrid: the question as text (BM25) and as a vector, merged, then
re-ranked by the semantic ranker. The reranker score, when present, is the
relevance score the evaluation records.
"""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from typing import Any, Protocol

from assistant.chunking import Chunk
from assistant.model import Embedder

SEMANTIC_CONFIGURATION = "default"
VECTOR_PROFILE = "default"
VECTOR_FIELD = "content_vector"
# The token audience of Azure AI Search's data plane.
SEARCH_SCOPE = "https://search.azure.com/.default"


@dataclass(frozen=True)
class Hit:
    chunk_id: str
    section: str
    content: str
    score: float


@dataclass(frozen=True)
class Retrieval:
    hits: list[Hit]
    embedding_tokens: int


class Retriever(Protocol):
    index: str

    def retrieve(self, question: str, top_k: int) -> Retrieval: ...


class IndexStore(Protocol):
    """What the index pipeline does to a search service."""

    def exists(self, name: str) -> bool: ...
    def create(self, name: str, dimensions: int) -> None: ...
    def upload(self, name: str, documents: list[dict[str, Any]]) -> None: ...
    def count(self, name: str) -> int: ...
    def names(self) -> list[str]: ...
    def delete(self, name: str) -> None: ...
    def get_chunks(self, name: str, ids: Iterable[str]) -> dict[str, Hit]: ...


def index_definition(name: str, dimensions: int) -> Any:
    """The schema every index version is created with."""
    from azure.search.documents.indexes.models import (
        HnswAlgorithmConfiguration,
        SearchableField,
        SearchField,
        SearchFieldDataType,
        SearchIndex,
        SemanticConfiguration,
        SemanticField,
        SemanticPrioritizedFields,
        SemanticSearch,
        SimpleField,
        VectorSearch,
        VectorSearchProfile,
    )

    return SearchIndex(
        name=name,
        description="Ledgerly documentation; built by the index pipeline, never edited.",
        fields=[
            SimpleField(name="id", type=SearchFieldDataType.String, key=True, filterable=True),
            SimpleField(name="section", type=SearchFieldDataType.String, filterable=True),
            SimpleField(name="document", type=SearchFieldDataType.String, filterable=True),
            SearchableField(name="title", analyzer_name="en.microsoft"),
            SearchableField(name="heading", analyzer_name="en.microsoft"),
            SearchableField(name="content", analyzer_name="en.microsoft"),
            SearchField(
                name=VECTOR_FIELD,
                type=SearchFieldDataType.Collection(SearchFieldDataType.Single),
                searchable=True,
                vector_search_dimensions=dimensions,
                vector_search_profile_name=VECTOR_PROFILE,
            ),
        ],
        vector_search=VectorSearch(
            algorithms=[HnswAlgorithmConfiguration(name="hnsw")],
            profiles=[
                VectorSearchProfile(name=VECTOR_PROFILE, algorithm_configuration_name="hnsw")
            ],
        ),
        semantic_search=SemanticSearch(
            default_configuration_name=SEMANTIC_CONFIGURATION,
            configurations=[
                SemanticConfiguration(
                    name=SEMANTIC_CONFIGURATION,
                    prioritized_fields=SemanticPrioritizedFields(
                        title_field=SemanticField(field_name="heading"),
                        content_fields=[SemanticField(field_name="content")],
                    ),
                )
            ],
        ),
    )


def to_document(chunk: Chunk, vector: list[float]) -> dict[str, Any]:
    return {
        "id": chunk.id,
        "section": chunk.section,
        "document": chunk.document,
        "title": chunk.title,
        "heading": chunk.heading,
        "content": chunk.content,
        VECTOR_FIELD: vector,
    }


def format_sources(hits: list[Hit]) -> str:
    """The numbered sources the prompt cites: [1], [2], ..."""
    return "\n\n".join(f"[{n}] {hit.content}" for n, hit in enumerate(hits, start=1))


# --------------------------------------------------------------------------
# Azure implementations (need a search service; not used by the unit tests)
# --------------------------------------------------------------------------


class AzureRetriever:
    def __init__(
        self,
        endpoint: str,
        index: str,
        embedder: Embedder,
        candidates: int,
        credential: Any,
    ) -> None:
        from azure.search.documents import SearchClient

        self.index = index
        self._client = SearchClient(endpoint, index, credential)
        self._embedder = embedder
        self._candidates = candidates

    def retrieve(self, question: str, top_k: int) -> Retrieval:
        from azure.search.documents.models import VectorizedQuery

        embedded = self._embedder.embed([question])
        results = self._client.search(
            search_text=question,
            vector_queries=[
                VectorizedQuery(
                    vector=embedded.vectors[0],
                    k_nearest_neighbors=self._candidates,
                    fields=VECTOR_FIELD,
                )
            ],
            query_type="semantic",
            semantic_configuration_name=SEMANTIC_CONFIGURATION,
            select=["id", "section", "content"],
            top=top_k,
        )
        hits = [
            Hit(
                chunk_id=r["id"],
                section=r["section"],
                content=r["content"],
                score=float(r.get("@search.reranker_score") or r.get("@search.score") or 0.0),
            )
            for r in results
        ]
        return Retrieval(hits, embedded.tokens)


class AzureIndexStore:
    def __init__(self, endpoint: str, credential: Any) -> None:
        from azure.search.documents.indexes import SearchIndexClient

        self._endpoint = endpoint
        self._credential = credential
        self._indexes = SearchIndexClient(endpoint, credential)

    def _documents(self, name: str) -> Any:
        from azure.search.documents import SearchClient

        return SearchClient(self._endpoint, name, self._credential)

    def exists(self, name: str) -> bool:
        return name in self.names()

    def create(self, name: str, dimensions: int) -> None:
        self._indexes.create_index(index_definition(name, dimensions))

    def upload(self, name: str, documents: list[dict[str, Any]]) -> None:
        results = self._documents(name).upload_documents(documents=documents)
        failed = [r.key for r in results if not r.succeeded]
        if failed:
            raise RuntimeError(f"{len(failed)} document(s) were not indexed: {failed[:5]}")

    def count(self, name: str) -> int:
        return int(self._documents(name).get_document_count())

    def names(self) -> list[str]:
        return list(self._indexes.list_index_names())

    def delete(self, name: str) -> None:
        self._indexes.delete_index(name)

    def get_chunks(self, name: str, ids: Iterable[str]) -> dict[str, Hit]:
        client = self._documents(name)
        found: dict[str, Hit] = {}
        for chunk_id in dict.fromkeys(ids):
            doc = client.get_document(key=chunk_id, selected_fields=["id", "section", "content"])
            found[chunk_id] = Hit(doc["id"], doc["section"], doc["content"], 0.0)
        return found
