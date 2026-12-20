import shutil
from pathlib import Path

import pytest

from assistant.config import ConfigError, index_name, load_index_config
from tests.conftest import ROOT


def _copy(tmp_path: Path) -> tuple[Path, Path]:
    shutil.copytree(ROOT / "knowledge", tmp_path / "knowledge")
    shutil.copy(ROOT / "index" / "config.yaml", tmp_path / "config.yaml")
    return tmp_path / "config.yaml", tmp_path / "knowledge"


def test_committed_config_loads():
    config = load_index_config()
    assert config.name_prefix == "ledgerly-docs"
    assert config.top_k <= config.candidates


def test_index_name_is_stable_and_content_addressed(tmp_path):
    config, knowledge = _copy(tmp_path)
    name = index_name(config, knowledge)
    assert name == index_name(config, knowledge)
    assert name.startswith("ledgerly-docs-") and len(name) == len("ledgerly-docs-") + 12
    # The committed files and an identical copy give the same name.
    assert name == index_name()


def test_any_document_change_gives_a_new_index(tmp_path):
    config, knowledge = _copy(tmp_path)
    before = index_name(config, knowledge)
    doc = knowledge / "billing.md"
    doc.write_text(doc.read_text() + "\n", encoding="utf-8")
    assert index_name(config, knowledge) != before


def test_a_config_change_gives_a_new_index(tmp_path):
    config, knowledge = _copy(tmp_path)
    before = index_name(config, knowledge)
    config.write_text(config.read_text().replace("max_chars: 1200", "max_chars: 900"))
    assert index_name(config, knowledge) != before


def test_a_new_document_gives_a_new_index(tmp_path):
    config, knowledge = _copy(tmp_path)
    before = index_name(config, knowledge)
    (knowledge / "zz.md").write_text("# Z\n\n## A\n\nText.\n", encoding="utf-8")
    assert index_name(config, knowledge) != before


@pytest.mark.parametrize(
    ("old", "new"),
    [
        ("top_k: 5", "top_k: 0"),
        ("candidates: 50", "candidates: 2"),  # fewer candidates than top_k
        ("dimensions: 1536", "dimensions: 10"),
        ("name_prefix: ledgerly-docs", "name_prefix: Ledgerly_Docs"),
        ("version: 1", "version: 2"),
    ],
)
def test_invalid_configs_are_refused(tmp_path, old, new):
    config, _ = _copy(tmp_path)
    config.write_text(config.read_text().replace(old, new))
    with pytest.raises(ConfigError):
        load_index_config(config)
