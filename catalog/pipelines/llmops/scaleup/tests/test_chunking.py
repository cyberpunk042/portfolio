import pytest

from assistant.chunking import ChunkingError, chunk_document, chunk_knowledge, sections, slug
from assistant.config import DEFAULT_KNOWLEDGE, load_index_config

DOC = """# Title

## First part

- one item
  continued
- two

A paragraph.

## Second
Text.
"""


def test_slug():
    assert slug("Changing plans") == "changing-plans"
    assert slug("Hours and response times") == "hours-and-response-times"


def test_one_chunk_per_short_section_with_title_and_heading():
    chunks = chunk_document("doc", DOC, 1000)
    assert [c.section for c in chunks] == ["doc#first-part", "doc#second"]
    assert chunks[0].id == "doc--first-part--1"
    assert chunks[0].content.startswith("Title — First part\n\n")
    assert "- one item\n  continued" in chunks[0].content


def test_long_sections_split_between_units_never_across_sections():
    chunks = chunk_document("doc", DOC, 60)
    first = [c for c in chunks if c.section == "doc#first-part"]
    assert len(first) > 1
    assert [c.id for c in first] == [f"doc--first-part--{n}" for n in range(1, len(first) + 1)]
    assert all(len(c.content) <= 60 for c in chunks)
    # A list item is never cut in two.
    assert sum("- one item\n  continued" in c.content for c in first) == 1


def test_a_unit_longer_than_max_chars_is_an_error():
    with pytest.raises(ChunkingError, match="exceeds max_chars"):
        chunk_document("doc", "# T\n\n## S\n\n" + "x" * 500 + "\n", 100)


@pytest.mark.parametrize(
    "text",
    [
        "## No title\n\nText.\n",
        "# T\n\nNo sections.\n",
        "# T\n\n## Same\n\nA.\n\n## Same\n\nB.\n",
        "# T\n\n## Empty\n\n## Next\n\nB.\n",
    ],
)
def test_malformed_documents_are_refused(text):
    with pytest.raises(ChunkingError):
        chunk_document("doc", text, 1000)


def test_the_knowledge_base_chunks_and_every_chunk_fits():
    config = load_index_config()
    chunks = chunk_knowledge(DEFAULT_KNOWLEDGE, config.max_chars)
    assert len({c.id for c in chunks}) == len(chunks)
    assert all(len(c.content) <= config.max_chars for c in chunks)
    assert len(sections(chunks)) >= 40
