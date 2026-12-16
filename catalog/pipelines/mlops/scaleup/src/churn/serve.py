"""HTTP inference service.

MODEL_PATH=artifacts/model.skops uvicorn churn.serve:app --port 8080
"""

from __future__ import annotations

import os
from functools import lru_cache
from typing import Literal

import pandas as pd
from fastapi import FastAPI
from pydantic import BaseModel, Field

from churn import FEATURES
from churn.model_io import load

MODEL_VERSION = os.environ.get("MODEL_VERSION", "dev")

app = FastAPI(title="churn", version=MODEL_VERSION)


class Customer(BaseModel):
    tenure_months: int = Field(ge=0, le=120)
    monthly_charges: float = Field(ge=0, le=500)
    support_tickets: int = Field(ge=0, le=100)
    contract: Literal["monthly", "annual", "two_year"]
    region: Literal["na", "eu", "apac"]


class Prediction(BaseModel):
    churn_probability: float
    model_version: str


@lru_cache(maxsize=1)
def model():
    # The model comes from the registry, baked into the image at build time.
    # skops loads only the types listed in churn.model_io.TRUSTED_TYPES.
    return load(os.environ.get("MODEL_PATH", "artifacts/model.skops"))


@app.get("/healthz")
def healthz() -> dict[str, str]:
    model()
    return {"status": "ok", "model_version": MODEL_VERSION}


@app.post("/predict")
def predict(customers: list[Customer]) -> list[Prediction]:
    frame = pd.DataFrame([c.model_dump() for c in customers], columns=FEATURES)
    proba = model().predict_proba(frame)[:, 1]
    return [
        Prediction(churn_probability=round(float(p), 4), model_version=MODEL_VERSION) for p in proba
    ]
