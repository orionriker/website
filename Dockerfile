# syntax=docker/dockerfile:1.4

# ── Base images ────────────────────────────────────────────────────────────────
# Defaults use Docker Hardened Images. Override with --build-arg to use custom
# bases built by the bun-base project (apko/melange, wolfi-based), e.g.:
#   --build-arg BUILDER_IMAGE=registry.example.com/bun-dev:1.4.0
#   --build-arg RUNTIME_IMAGE=registry.example.com/bun-runtime:1.4.0

# NOTE: dhi.io has no bun 1.4 images yet (as of 2026-08-21); defaults pinned to 1.3.
ARG BUILDER_IMAGE=dhi.io/bun:1.3-alpine3.22-dev
ARG RUNTIME_IMAGE=dhi.io/bun:1.3-alpine3.22

FROM --platform=$TARGETPLATFORM ${BUILDER_IMAGE} AS builder
WORKDIR /app

FROM --platform=$TARGETPLATFORM ${RUNTIME_IMAGE} AS runtime
WORKDIR /app

# ── Tini ───────────────────────────────────────────────────────────────────────
FROM builder AS tini

# Normalize install path: alpine -> /sbin/tini, wolfi -> /usr/bin/tini
RUN apk add --no-cache tini && cp "$(command -v tini)" /tini

# ── Runtime dependencies ───────────────────────────────────────────────────────
FROM builder AS runtime-deps
WORKDIR /app

COPY package.json bun.lock ./

# Keep only the binary matching the base image's libc; Bun installs both.
RUN --mount=type=cache,id=bun-cache,target=/root/.bun/install/cache \
    bun install --frozen-lockfile --production \
    && if [ -e /lib/ld-musl-*.so* ]; then \
         rm -rf node_modules/@napi-rs/image-linux-*-gnu; \
       else \
         rm -rf node_modules/@napi-rs/image-linux-*-musl; \
       fi

# ── Release ────────────────────────────────────────────────────────────────────
FROM runtime AS release

# scripts/build.sh builds the portable dist/ before running docker buildx.
COPY --chown=nonroot:nonroot --from=runtime-deps /app/node_modules/@napi-rs ./node_modules/@napi-rs
COPY --chown=nonroot:nonroot ./dist ./dist
COPY --chown=nonroot:nonroot ./public ./public-default

COPY --chown=nonroot:nonroot ./scripts/docker/entrypoint.mts ./entrypoint.mts
COPY --chown=nonroot:nonroot ./scripts/docker/healthcheck.mts ./healthcheck.mts

COPY --from=tini /tini /bin/tini

ENV HOST=0.0.0.0 PORT=4321 NODE_ENV=production
EXPOSE 4321
USER nonroot

HEALTHCHECK --start-period=20s --interval=30s --timeout=3s --retries=3 \
    CMD ["bun", "--bun", "/app/healthcheck.mts"]
ENTRYPOINT ["/bin/tini", "--", "bun", "--bun", "/app/entrypoint.mts"]
CMD ["bun", "--bun", "/app/dist/server/entry.mjs"]
