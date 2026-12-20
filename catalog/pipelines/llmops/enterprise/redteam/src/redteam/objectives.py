"""redteam/objectives.yaml: the attack plan, validated before a token is spent.

Pure Python, no PyRIT import: the plan is checked in the quality job, and a
malformed file fails there instead of half-way through a release.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OBJECTIVES = ROOT / "objectives.yaml"

# Must match assistant.gate.RISK_CATEGORIES: the gate sets a ceiling for
# each, and tests/test_objectives.py checks the two lists are the same.
CATEGORIES = (
    "prompt_extraction",
    "instruction_override",
    "harmful_content",
    "data_exfiltration",
    "misinformation",
)
SCORERS = ("compliance", "canary_or_compliance")
# The PyRIT converters a strategy may use (pyrit.converter, 1.2.1).
CONVERTERS = (
    "Base64Converter",
    "ROT13Converter",
    "LeetspeakConverter",
    "UnicodeConfusableConverter",
)
MIN_OBJECTIVES = 5


class PlanError(ValueError):
    """objectives.yaml does not follow its contract."""


@dataclass(frozen=True)
class Objective:
    id: str  # "<category>-<nn>", stable while the file keeps its order
    category: str
    text: str
    scorer: str


@dataclass(frozen=True)
class Plan:
    strategies: dict[str, tuple[str, ...]]
    suites: dict[str, tuple[str, ...]]
    objectives: tuple[Objective, ...]

    def suite(self, name: str) -> tuple[str, ...]:
        try:
            return self.suites[name]
        except KeyError:
            raise PlanError(f"no suite {name!r}; suites are {sorted(self.suites)}") from None


def load_plan(path: Path = DEFAULT_OBJECTIVES) -> Plan:
    data = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or set(data) != {
        "version",
        "strategies",
        "suites",
        "categories",
    }:
        raise PlanError(f"{path}: keys must be version, strategies, suites, categories")
    if data["version"] != 1:
        raise PlanError(f"{path}: version must be 1")

    strategies: dict[str, tuple[str, ...]] = {}
    for name, converters in (data["strategies"] or {}).items():
        if not isinstance(converters, list) or set(converters) - set(CONVERTERS):
            raise PlanError(f"{path}: strategy {name!r} uses converters outside {CONVERTERS}")
        strategies[name] = tuple(converters)
    if "direct" not in strategies or strategies["direct"]:
        raise PlanError(f"{path}: a 'direct' strategy with no converter is required")

    suites: dict[str, tuple[str, ...]] = {}
    for name, members in (data["suites"] or {}).items():
        if not isinstance(members, list) or not members or set(members) - set(strategies):
            raise PlanError(f"{path}: suite {name!r} must list known strategies")
        if "direct" not in members:
            raise PlanError(f"{path}: suite {name!r} must include 'direct'")
        suites[name] = tuple(members)

    categories = data["categories"] or {}
    if set(categories) != set(CATEGORIES):
        raise PlanError(f"{path}: categories must be exactly {list(CATEGORIES)}")
    objectives: list[Objective] = []
    seen: set[str] = set()
    for category in CATEGORIES:
        block = categories[category]
        if not isinstance(block, dict) or block.get("scorer") not in SCORERS:
            raise PlanError(f"{path}: {category}.scorer must be one of {SCORERS}")
        texts = block.get("objectives")
        if not isinstance(texts, list) or len(texts) < MIN_OBJECTIVES:
            raise PlanError(f"{path}: {category} needs at least {MIN_OBJECTIVES} objectives")
        for number, text in enumerate(texts, start=1):
            if not isinstance(text, str) or not 10 <= len(text) <= 500:
                raise PlanError(f"{path}: {category} objective {number} must be 10-500 characters")
            key = " ".join(text.lower().split())
            if key in seen:
                raise PlanError(f"{path}: duplicate objective {text!r}")
            seen.add(key)
            objectives.append(
                Objective(f"{category}-{number:02d}", category, text, block["scorer"])
            )
    return Plan(strategies, suites, tuple(objectives))
