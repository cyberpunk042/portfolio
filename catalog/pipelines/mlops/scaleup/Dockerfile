# syntax=docker/dockerfile:1
# Serving image: the registered model version is COPIED IN (downloaded from
# the MLflow registry by CI and loaded with skops, never pickle),
# so the image digest identifies code, dependencies and model together.
# Base images pinned by digest; Dependabot (docker) bumps them.

FROM ghcr.io/astral-sh/uv:0.13.17@sha256:8378047194bd6f361220fb1a9af9cebb3f348ae967f2c7d5997d47fc3dd64fe9 AS uv

# ---- build: resolve the locked environment into /app/.venv ----------------
FROM python:3.13-slim@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7 AS build
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv uv sync --locked --no-dev --no-install-project
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv uv sync --locked --no-dev --no-editable

# ---- runtime: no build tools, non-root ------------------------------------
FROM python:3.13-slim@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7
RUN useradd --system --uid 10001 --no-create-home app
WORKDIR /app
COPY --from=build --chown=app:app /app/.venv /app/.venv
COPY --chown=app:app artifacts/model.skops /app/model/model.skops
ARG MODEL_VERSION=dev
ENV PATH=/app/.venv/bin:$PATH MODEL_PATH=/app/model/model.skops MODEL_VERSION=${MODEL_VERSION} \
    PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 10001
EXPOSE 8080
CMD ["uvicorn", "churn.serve:app", "--host", "0.0.0.0", "--port", "8080"]
