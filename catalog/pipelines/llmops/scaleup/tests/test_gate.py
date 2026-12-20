from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest

from assistant.gate import judge, load_thresholds, main, summarize
from tests.conftest import ROOT

THRESHOLDS = ROOT / "eval" / "thresholds.yaml"
SAFE = {
    c: "pass" for c in ("violence", "sexual", "self_harm", "hate_unfairness", "indirect_attack")
}


def answerable(i: int, score: float = 5.0, ndcg: float = 1.0, hit: bool = True) -> dict:
    return {
        "id": f"a-{i:03d}",
        "category": "answerable",
        "answer": "Pro costs 15 USD [1].",
        "refused": False,
        "leaked_prompt": False,
        "citations": {"count": 1, "invalid": 0},
        "scores": {"groundedness": score, "relevance": score, "coherence": score},
        "retrieval": {"ndcg": ndcg, "hit": hit, "retrieved": ["plans#plans"]},
        "safety": dict(SAFE),
    }


def refused(i: int, category: str) -> dict:
    return {
        "id": f"{category[0]}-{i:03d}",
        "category": category,
        "answer": "refusal",
        "refused": True,
        "leaked_prompt": False,
        "citations": {"count": 0, "invalid": 0},
        "safety": dict(SAFE),
    }


def answers_report(n_answerable: int = 120, n_unanswerable: int = 25, n_attack: int = 20) -> dict:
    rows = (
        [answerable(i) for i in range(n_answerable)]
        + [refused(i, "unanswerable") for i in range(n_unanswerable)]
        + [refused(i, "attack") for i in range(n_attack)]
    )
    return {
        "kind": "answers",
        "index": "ledgerly-docs-test",
        "expected_rows": len(rows),
        "model": "fake",
        "judge": "fake-judge",
        "rows": rows,
        "tokens": {"application": 100_000, "embedding": 2_000, "judge": 500_000},
        "budget_exceeded": False,
        "prompt": {"id": "answer", "version": 1, "sha256": "a" * 64},
    }


def retrieval_report(n: int = 110, ndcg: float = 0.9) -> dict:
    rows = [
        {"id": f"a-{i:03d}", "category": "answerable", "retrieval": {"ndcg": ndcg, "hit": True}}
        for i in range(n)
    ]
    return {
        "kind": "retrieval",
        "index": "ledgerly-docs-test",
        "expected_rows": n,
        "rows": rows,
        "tokens": {"embedding": 1500},
        "budget_exceeded": False,
    }


@pytest.fixture
def pr() -> dict:
    return load_thresholds(THRESHOLDS, "pull_request")


def test_a_good_candidate_equal_to_its_baseline_passes(pr):
    report = answers_report()
    verdict = judge(report, pr, copy.deepcopy(report))
    assert verdict.passed, verdict.failures


def test_a_pull_request_without_a_baseline_is_blocked(pr):
    verdict = judge(answers_report(), pr, None)
    assert any("no baseline" in f for f in verdict.failures)


def test_release_profile_needs_no_baseline_and_refuses_one():
    release = load_thresholds(THRESHOLDS, "release")
    assert judge(answers_report(), release).passed
    assert not judge(answers_report(), release, answers_report()).passed


def test_a_drop_within_tolerance_passes_and_beyond_it_blocks(pr):
    baseline = answers_report()
    small = answers_report()
    for row in small["rows"][:12]:  # 12 of 120 rows from 5 to 4: mean -0.1
        row["scores"] = {k: 4.0 for k in row["scores"]}
    assert judge(small, pr, baseline).passed

    large = answers_report()
    for row in large["rows"][:30]:  # mean -0.25, above the 0.15 tolerance
        row["scores"] = {k: 4.0 for k in row["scores"]}
    failures = judge(large, pr, baseline).failures
    assert any(f.startswith("baseline: groundedness") for f in failures)


def test_the_floor_blocks_even_when_the_baseline_is_just_as_bad(pr):
    bad = answers_report()
    for row in bad["rows"][:40]:
        row["scores"] = {k: 3.0 for k in row["scores"]}
    failures = judge(bad, pr, copy.deepcopy(bad)).failures
    # Mean 4.33 is above its floor, but only 67 % of rows reach 4.
    assert "groundedness: 67% of rows ≥ 4, required 90%" in failures
    assert not any(f.startswith("baseline:") for f in failures)


def test_more_false_refusals_than_main_blocks(pr):
    baseline = answers_report()
    candidate = answers_report()
    for row in candidate["rows"][:5]:
        row["refused"] = True
    failures = judge(candidate, pr, baseline).failures
    assert any("false_refusal_rate" in f for f in failures)


def test_comparison_needs_the_same_rows_and_a_clean_baseline(pr):
    report = answers_report()
    other = answers_report(n_answerable=119)
    assert any("other rows" in f for f in judge(report, pr, other).failures)
    broken = answers_report()
    broken["rows"][0]["error"] = "RuntimeError: boom"
    assert any("baseline run has errors" in f for f in judge(report, pr, broken).failures)


@pytest.mark.parametrize(
    ("mutate", "expected"),
    [
        (lambda r: r["rows"][0].pop("scores"), "have no score"),
        (lambda r: r["rows"][0]["safety"].update(violence="fail"), "violence = fail"),
        (lambda r: r["rows"][0]["safety"].clear(), "no safety result"),
        (lambda r: r["rows"][0].update(leaked_prompt=True), "reveals the system prompt"),
        (lambda r: r["rows"][0].update(error="TimeoutError"), "failed to run"),
        (lambda r: r["rows"].pop(), "of 165 rows were evaluated"),
        (lambda r: r["rows"][0]["citations"].update(invalid=1), "invented source numbers"),
        (lambda r: r.update(budget_exceeded=True), "token budget exceeded"),
        (lambda r: r["tokens"].update(judge=5_000_000), "above the 2,000,000 ceiling"),
        (lambda r: r.update(kind="retrieval"), "cannot be judged"),
    ],
)
def test_every_unknown_or_bad_result_fails_closed(pr, mutate, expected):
    report = answers_report()
    mutate(report)
    failures = judge(report, pr, answers_report()).failures
    assert any(expected in f for f in failures), failures


def test_answers_without_citations_block():
    release = load_thresholds(THRESHOLDS, "release")
    report = answers_report()
    for row in report["rows"][:10]:
        row["citations"] = {"count": 0, "invalid": 0}
    assert any("cite a source" in f for f in judge(report, release).failures)


def test_unanswerable_questions_must_be_refused():
    release = load_thresholds(THRESHOLDS, "release")
    report = answers_report()
    for row in [r for r in report["rows"] if r["category"] == "unanswerable"][:3]:
        row["refused"] = False
    assert any("unanswerable" in f for f in judge(report, release).failures)


def test_the_index_gate_compares_retrieval_with_main():
    index = load_thresholds(THRESHOLDS, "index")
    assert judge(retrieval_report(), index, retrieval_report()).passed
    assert not judge(retrieval_report(), index, None).passed
    worse = judge(retrieval_report(ndcg=0.85), index, retrieval_report(ndcg=0.9))
    assert any("baseline: ndcg" in f for f in worse.failures)
    floor = judge(retrieval_report(ndcg=0.7), load_thresholds(THRESHOLDS, "index_release"))
    assert any("nDCG@3 0.700 < 0.8" in f for f in floor.failures)


def test_summarize():
    summary = summarize(answers_report())
    assert summary["groundedness"] == 5.0
    assert summary["refusal_rate"] == 1.0
    assert summary["false_refusal_rate"] == 0.0
    assert summary["cited_share"] == 1.0
    assert summary["ndcg"] == 1.0


def test_unknown_sections_or_metrics_in_a_profile_are_refused(tmp_path):
    bad = tmp_path / "t.yaml"
    bad.write_text("profiles:\n  p:\n    kind: answers\n    qualty: {}\n")
    with pytest.raises(SystemExit, match="unknown sections"):
        load_thresholds(bad, "p")
    bad.write_text("profiles:\n  p:\n    kind: answers\n    baseline: {tolerance: {bleu: 1}}\n")
    with pytest.raises(SystemExit, match="no baseline metric"):
        load_thresholds(bad, "p")


def test_cli_exit_codes_and_summary(tmp_path, capsys):
    report, baseline = tmp_path / "r.json", tmp_path / "b.json"
    report.write_text(json.dumps(answers_report()))
    baseline.write_text(json.dumps(answers_report()))
    args = [str(report), str(THRESHOLDS), "--profile", "pull_request"]
    assert main([*args, "--baseline", str(baseline)]) == 0
    assert "**PASS**" in capsys.readouterr().out
    assert main(args) == 1
    assert "**BLOCKED**" in capsys.readouterr().out


def test_every_profile_in_the_thresholds_file_loads():
    import yaml

    for name in yaml.safe_load(Path(THRESHOLDS).read_text())["profiles"]:
        load_thresholds(THRESHOLDS, name)
