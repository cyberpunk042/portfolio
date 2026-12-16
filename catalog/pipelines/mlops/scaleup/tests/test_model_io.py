import pytest
import skops.io as sio

from churn import FEATURES, LABEL
from churn.model_io import load, save
from churn.train import build_pipeline
from scripts.make_synthetic_data import generate


class NotTrusted:
    """Stands in for anything a tampered model file could smuggle in."""


def test_round_trip(tmp_path):
    df = generate(rows=1200, seed=5)
    model = build_pipeline({"seed": 0, "model": {"max_iter": 20}}).fit(df[FEATURES], df[LABEL])
    save(model, tmp_path / "m.skops")
    loaded = load(tmp_path / "m.skops")
    assert (loaded.predict_proba(df[FEATURES]) == model.predict_proba(df[FEATURES])).all()


def test_refuses_types_outside_the_trusted_list(tmp_path):
    sio.dump({"payload": NotTrusted()}, tmp_path / "evil.skops")
    with pytest.raises(sio.exceptions.UntrustedTypesFoundException):
        load(tmp_path / "evil.skops")
