"""The index configuration, and the content-addressed index name.

The name of an index is derived from what it contains: index/config.yaml and
every document in knowledge/. Two runs over the same files compute the same
name, so a pull request that changes no document reuses the index main
already built, and a change to one sentence produces a new index next to the
old one. Nothing is rebuilt in place.
"""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONFIG = ROOT / "index" / "config.yaml"
DEFAULT_KNOWLEDGE = ROOT / "knowledge"

# Azure AI Search index names: lowercase letters, digits and dashes, starting
# with a letter or digit, at most 128 characters.
_PREFIX = re.compile(r"^[a-z][a-z0-9-]{0,100}$")


class ConfigError(ValueError):
    """index/config.yaml does not follow its contract."""


@dataclass(frozen=True)
class IndexConfig:
    name_prefix: str
    max_chars: int
    embedding_model: str
    dimensions: int
    top_k: int
    candidates: int


def _int(data: dict, key: str, low: int, high: int, where: str) -> int:
    value = data.get(key)
    if not isinstance(value, int) or isinstance(value, bool) or not low <= value <= high:
        raise ConfigError(f"{where}.{key} must be an integer in [{low}, {high}]")
    return value


def load_index_config(path: Path = DEFAULT_CONFIG) -> IndexConfig:
    data = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ConfigError(f"{path}: expected a mapping")
    expected = {"version", "name_prefix", "chunking", "embedding", "retrieval"}
    if set(data) != expected:
        raise ConfigError(f"{path}: keys must be exactly {sorted(expected)}")
    if data["version"] != 1:
        raise ConfigError(f"{path}: version must be 1")
    prefix = data["name_prefix"]
    if not isinstance(prefix, str) or not _PREFIX.match(prefix):
        raise ConfigError(f"{path}: name_prefix must be lowercase letters, digits and dashes")

    chunking, embedding, retrieval = data["chunking"], data["embedding"], data["retrieval"]
    for name, block in (("chunking", chunking), ("embedding", embedding), ("retrieval", retrieval)):
        if not isinstance(block, dict):
            raise ConfigError(f"{path}: {name} must be a mapping")
    model = embedding.get("model")
    if not isinstance(model, str) or not model.strip():
        raise ConfigError(f"{path}: embedding.model must be a model name")

    top_k = _int(retrieval, "top_k", 1, 20, "retrieval")
    return IndexConfig(
        name_prefix=prefix,
        max_chars=_int(chunking, "max_chars", 200, 8000, "chunking"),
        embedding_model=model,
        dimensions=_int(embedding, "dimensions", 64, 4096, "embedding"),
        top_k=top_k,
        candidates=_int(retrieval, "candidates", top_k, 1000, "retrieval"),
    )


def knowledge_files(knowledge: Path = DEFAULT_KNOWLEDGE) -> list[Path]:
    files = sorted(knowledge.glob("*.md"))
    if not files:
        raise ConfigError(f"{knowledge}: no documents")
    return files


def index_name(config: Path = DEFAULT_CONFIG, knowledge: Path = DEFAULT_KNOWLEDGE) -> str:
    """`<name_prefix>-<first 12 hex digits of the content hash>`."""
    prefix = load_index_config(config).name_prefix
    digest = hashlib.sha256()
    digest.update(b"config\0" + config.read_bytes() + b"\0")
    for path in knowledge_files(knowledge):
        digest.update(path.name.encode() + b"\0" + path.read_bytes() + b"\0")
    return f"{prefix}-{digest.hexdigest()[:12]}"
