"""Save and load the model with skops, never pickle.

A pickle file runs arbitrary code when it is loaded. From Scale-up on, models
travel through a shared registry, so a model file is untrusted input to every
service that loads it. skops refuses any type that is not listed below; the
list lives in code, so widening it is a reviewed change, not something a model
file can do by itself.
"""

from __future__ import annotations

from pathlib import Path

import skops.io as sio
from sklearn.pipeline import Pipeline

# Types skops does not trust by default but this model legitimately contains.
# A new model architecture that needs more types fails loudly in CI until a
# reviewer adds them here.
TRUSTED_TYPES = ["sklearn.ensemble._hist_gradient_boosting.predictor.TreePredictor"]


def save(model: Pipeline, path: str | Path) -> None:
    untrusted = set(sio.get_untrusted_types(data=sio.dumps(model))) - set(TRUSTED_TYPES)
    if untrusted:
        raise ValueError(f"model contains types not in TRUSTED_TYPES: {sorted(untrusted)}")
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sio.dump(model, path)


def load(path: str | Path) -> Pipeline:
    return sio.load(path, trusted=TRUSTED_TYPES)
