# syntax=docker/dockerfile:1
# Multi-stage build for a Node.js (TypeScript) HTTP service.
# Base images are pinned by digest; Dependabot (docker ecosystem) bumps them.

# ---- build: full toolchain, dev dependencies, compiled output -------------
FROM node:26-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --ignore-scripts
COPY . .
RUN npm run build && npm prune --omit=dev

# ---- runtime: distroless, non-root, no shell, no package manager ----------
FROM gcr.io/distroless/nodejs24-debian13:nonroot@sha256:5fdb66b60fd1637afb585b529db7d4a3c58df77d6deecae93e6fb918844497fe
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build --chown=nonroot:nonroot /app/node_modules ./node_modules
COPY --from=build --chown=nonroot:nonroot /app/dist ./dist
COPY --from=build --chown=nonroot:nonroot /app/package.json ./
# Cloud Run injects PORT (default 8080); the service must listen on it.
EXPOSE 8080
# Explicit, so a base-image change cannot silently fall back to root.
USER nonroot:nonroot
CMD ["dist/server.js"]
