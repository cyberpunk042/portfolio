"""Split knowledge/ into chunks that never cross a section.

Every document is Markdown with one `# Title` and `## Section` headings.
A section has a stable key, `<file stem>#<heading slug>` (for example
`billing#refunds`), which the evaluation dataset uses as its retrieval
label. A chunk belongs to exactly one section, so the label survives a
change of chunk size: only the chunk ids change, never the sections.

A section longer than `max_chars` is split between paragraphs or list items,
never inside one.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

from assistant.config import knowledge_files

_SLUG = re.compile(r"[^a-z0-9]+")


class ChunkingError(ValueError):
    """A document that does not follow the knowledge/ conventions."""


@dataclass(frozen=True)
class Chunk:
    id: str  # search document key: <stem>--<slug>--<n>
    section: str  # retrieval label: <stem>#<slug>
    document: str
    title: str
    heading: str
    content: str  # title and heading, then the text: what is embedded and searched


def slug(text: str) -> str:
    return _SLUG.sub("-", text.lower()).strip("-")


def _units(body: str) -> list[str]:
    """Paragraphs and top-level list items, each kept whole."""
    units: list[str] = []
    current: list[str] = []
    for line in body.splitlines():
        starts_item = line.startswith("- ")
        if (not line.strip() or starts_item) and current:
            units.append("\n".join(current).strip())
            current = []
        if line.strip():
            current.append(line)
    if current:
        units.append("\n".join(current).strip())
    return [u for u in units if u]


def chunk_document(stem: str, text: str, max_chars: int) -> list[Chunk]:
    lines = text.splitlines()
    titles = [line[2:].strip() for line in lines if line.startswith("# ")]
    if len(titles) != 1:
        raise ChunkingError(f"{stem}: expected exactly one '# ' title, found {len(titles)}")
    title = titles[0]

    sections: list[tuple[str, list[str]]] = []
    for line in lines:
        if line.startswith("## "):
            sections.append((line[3:].strip(), []))
        elif sections and not line.startswith("# "):
            sections[-1][1].append(line)
    if not sections:
        raise ChunkingError(f"{stem}: no '## ' sections")

    chunks: list[Chunk] = []
    seen: set[str] = set()
    for heading, body_lines in sections:
        key = slug(heading)
        if not key or key in seen:
            raise ChunkingError(f"{stem}: empty or duplicate section heading {heading!r}")
        seen.add(key)
        header = f"{title} — {heading}\n\n"
        budget = max_chars - len(header)
        parts: list[list[str]] = [[]]
        for unit in _units("\n".join(body_lines)):
            if len(unit) > budget:
                raise ChunkingError(
                    f"{stem}#{key}: a paragraph of {len(unit)} characters exceeds max_chars"
                )
            if parts[-1] and len("\n".join([*parts[-1], unit])) > budget:
                parts.append([])
            parts[-1].append(unit)
        if not parts[0]:
            raise ChunkingError(f"{stem}#{key}: the section is empty")
        for number, part in enumerate(parts, start=1):
            chunks.append(
                Chunk(
                    id=f"{stem}--{key}--{number}",
                    section=f"{stem}#{key}",
                    document=stem,
                    title=title,
                    heading=heading,
                    content=header + "\n".join(part),
                )
            )
    return chunks


def chunk_knowledge(knowledge: Path, max_chars: int) -> list[Chunk]:
    chunks: list[Chunk] = []
    for path in knowledge_files(knowledge):
        if not re.fullmatch(r"[a-z][a-z0-9-]*", path.stem):
            raise ChunkingError(f"{path.name}: file names are lowercase letters, digits, dashes")
        chunks.extend(chunk_document(path.stem, path.read_text(encoding="utf-8"), max_chars))
    return chunks


def sections(chunks: list[Chunk]) -> set[str]:
    return {c.section for c in chunks}
