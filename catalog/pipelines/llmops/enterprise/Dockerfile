# syntax=docker/dockerfile:1
# Serving image: the code, the locked dependencies, the prompt file and the
# index configuration (top_k, vector size). The image digest therefore
# identifies the exact prompt that was evaluated. The documents are NOT in
# the image: they live in the search index, whose name is set per revision
# (SEARCH_INDEX). Neither the evaluation tools nor the red-team project
# (redteam/, PyRIT) are inside: .dockerignore admits only what is listed.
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
COPY --chown=app:app prompts /app/prompts
COPY --chown=app:app index/config.yaml /app/index/config.yaml
ENV PATH=/app/.venv/bin:$PATH \
    PROMPT_PATH=/app/prompts/answer.yaml INDEX_CONFIG_PATH=/app/index/config.yaml \
    PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 10001
EXPOSE 8080
CMD ["uvicorn", "assistant.serve:app_from_env", "--factory", "--host", "0.0.0.0", "--port", "8080"]
