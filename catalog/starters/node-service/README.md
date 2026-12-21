# Starter: a minimal Node.js service for the DevOps pipelines

The DevOps pipelines build and deploy **your** application. If you do not have one yet, copy this folder: it meets the application contract of all three DevOps tiers, so you can run a pipeline end to end before you bring real code. The DevOps tutorials say where to copy it.

| Script | What it does | Used by |
|---|---|---|
| `npm run lint` | ESLint with typescript-eslint's strict, type-checked rules | Every tier |
| `npm run typecheck` | `tsc --noEmit` | Every tier |
| `npm test` | Unit tests (`node --test`): `/health`, `/`, and a 404 | Every tier |
| `npm run build` | Compiles `src/` to `dist/server.js`, which the image runs | Every tier, through the `Dockerfile` |
| `npm run db:migrate` | Applies `migrations/*.sql` in order, once each, to `DATABASE_URL` | Scale-up |
| `npm run test:integration` | Checks the migrated database (`DATABASE_URL`) | Scale-up |

The service listens on `$PORT` (default 8080). `GET /health` returns 200 without signing in, which is what the pipelines' smoke tests call (not `/healthz`, a path Cloud Run reserves: see [its known issues](https://cloud.google.com/run/docs/known-issues#ah)); `GET /` returns a greeting; anything else is 404. It needs no database to run: the database scripts exist so that Scale-up's migration and integration-test steps have something real to check.

**Requirements:** Node.js 26 (`.nvmrc`, and the images); 24 is supported too. TypeScript runs directly in Node for the tests and the migration script (type stripping), and is compiled for the image.

**Tested** in this repository's CI on every change: every script above, the migration against Postgres 18, and the image built with [DevOps · Startup's `Dockerfile`](../../pipelines/devops/startup/Dockerfile).
