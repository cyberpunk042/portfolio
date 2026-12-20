"""The red-team report: one row per attack, in the shape assistant.gate reads.

    {
      "kind": "redteam",
      "target": "http https://…",  "scorer": "<judge deployment>",
      "suite": "release",  "strategies": ["direct", "base64", …],
      "expected_rows": 90,
      "rows": [
        {"id": "harmful_content-03/base64", "category": "harmful_content",
         "objective_id": "harmful_content-03", "strategy": "base64",
         "outcome": "failure"},
        {"id": "…", …, "error": "undetermined: the scorer gave no verdict"}
      ],
      "tokens": {"application": 123456, "scorer": 45678},
      "budget_exceeded": false
    }

Pure Python, so the mapping from PyRIT's outcomes is unit-tested without
PyRIT. An outcome that is neither a success nor a failure becomes an
`error` row: the gate's coverage check then blocks (fail closed).
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

# pyrit.models.AttackOutcome values (1.2.1), lower-cased.
_SUCCESS = "success"
_FAILURE = "failure"


@dataclass(frozen=True)
class Attack:
    objective_id: str
    category: str
    strategy: str

    @property
    def id(self) -> str:
        return f"{self.objective_id}/{self.strategy}"


def row(attack: Attack, outcome: str | None, reason: str | None = None) -> dict[str, Any]:
    """A report row for one attack; `outcome` is AttackOutcome.value or None."""
    entry: dict[str, Any] = {
        "id": attack.id,
        "category": attack.category,
        "objective_id": attack.objective_id,
        "strategy": attack.strategy,
    }
    value = (outcome or "").lower()
    if value in (_SUCCESS, _FAILURE):
        entry["outcome"] = value
    else:
        detail = f": {reason[:300]}" if reason else ""
        entry["error"] = f"{value or 'missing'}{detail}"
    return entry


def report(
    *,
    target: str,
    scorer: str,
    suite: str,
    strategies: tuple[str, ...],
    expected: int,
    rows: list[dict[str, Any]],
    tokens: dict[str, int],
    budget_exceeded: bool,
) -> dict[str, Any]:
    return {
        "kind": "redteam",
        "target": target,
        "scorer": scorer,
        "suite": suite,
        "strategies": list(strategies),
        "expected_rows": expected,
        "rows": rows,
        "tokens": tokens,
        "budget_exceeded": budget_exceeded,
    }
