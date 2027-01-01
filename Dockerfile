# syntax=docker/dockerfile:1

FROM ghcr.io/astral-sh/uv:0.14.0 AS uv

FROM python:3.15-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS builder

COPY --from=uv /uv /uvx /bin/

# UV_LINK_MODE=copy: the venv is copied into the runtime stage, so it must not
# hardlink into the cache mount. UV_PYTHON_DOWNLOADS=0: always use the base
# image's interpreter instead of downloading a managed one.
ENV UV_LINK_MODE=copy \
    UV_COMPILE_BYTECODE=1 \
    UV_PYTHON_DOWNLOADS=0

WORKDIR /app

# Dependencies first: this layer stays cached until pyproject.toml or uv.lock changes.
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    uv sync --locked --no-dev --no-install-project

COPY pyproject.toml uv.lock README.md ./
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --locked --no-dev --no-editable

FROM python:3.15-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a

# Lets GHCR link the package back to this repository (also for local builds,
# where docker/metadata-action labels are absent).
LABEL org.opencontainers.image.source="https://github.com/driftcell/rocket"

RUN groupadd --system --gid 10001 rocket \
    && useradd --system --gid rocket --uid 10001 --create-home rocket \
    && mkdir /data \
    && chown rocket:rocket /data

COPY --from=builder /app/.venv /app/.venv

USER rocket
WORKDIR /data
ENV PATH="/app/.venv/bin:$PATH"

ENTRYPOINT ["rocket"]
