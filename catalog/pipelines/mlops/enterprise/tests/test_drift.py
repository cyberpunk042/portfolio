import json

import pytest

from scripts.drift_check import main
from scripts.make_synthetic_data import generate


@pytest.fixture
def files(tmp_path):
    generate(rows=3000, seed=7).to_csv(tmp_path / "reference.csv", index=False)
    policy = {"min_current_rows": 500, "drifted_share_trigger": 0.5}
    (tmp_path / "policy.json").write_text(json.dumps(policy))
    return tmp_path


def _run(files, current_rows, seed, drift):
    generate(rows=current_rows, seed=seed, drift=drift).to_csv(files / "current.csv", index=False)
    code = main(
        [
            *("--reference", str(files / "reference.csv")),
            *("--current", str(files / "current.csv")),
            *("--policy", str(files / "policy.json")),
            *("--out", str(files / "drift.json"), "--report", str(files / "drift.html")),
        ]
    )
    return code, json.loads((files / "drift.json").read_text()) if code != 2 else None


@pytest.mark.parametrize("rows", [800, 2000])  # p-value tests, then distance metrics
def test_same_population_is_not_drift(files, rows):
    code, result = _run(files, rows, seed=9, drift=0.0)
    assert code == 0, result
    assert (files / "drift.html").stat().st_size > 0


@pytest.mark.parametrize("rows", [800, 2000])
def test_shifted_population_is_drift(files, rows):
    code, result = _run(files, rows, seed=9, drift=0.25)
    assert code == 1
    assert result["columns"]["tenure_months"]["drifted"]
    assert not result["columns"]["region"]["drifted"]  # region is not shifted by the generator


def test_too_few_production_rows_cannot_decide(files):
    code, _ = _run(files, 100, seed=9, drift=0.0)
    assert code == 2
