# DevOps — Startup: one workflow from pull request to production

> **Size:** 1–15 engineers, one product, no platform team.
> **Goal:** every merge to `main` reaches production in minutes, and a bad release can never take traffic.
> **Platform:** GitHub Actions → Google Cloud Run, authenticated with OIDC (no stored keys).

A single file, [`.github/workflows/ci-cd.yml`](./.github/workflows/ci-cd.yml), does all of it. It is deliberately boring: three jobs, no reusable workflows, no matrix, nothing a new hire can't read in five minutes.

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A small team shipping one service | You deploy from `main` several times a day and want it automatic | You need a staging environment, a human approval, or several services (→ [Scale-up](../scaleup/README.md)) |
| A solo founder / first DevOps hire | You want production-grade safety without running Kubernetes | Integration tests need real databases, or compliance asks *who approved what* |

What this tier intentionally **does not** have, and why:

- **No staging environment.** At this size a staging environment is mostly drift and cost. The *candidate revision* (§3.3) is a production-identical preview that lives for the length of a smoke test.
- **No manual approval.** Review happens on the pull request. A second gate after merge slows every release and rarely catches anything the PR review didn't.
- **No Kubernetes.** Cloud Run gives revisions, traffic splitting and scale-to-zero without a cluster to operate.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  PR[pull_request] --> V[verify]
  M[push to main] --> V --> I[image<br/>build + push by digest] --> D[deploy<br/>candidate · smoke · shift]
  D -->|smoke fails| X[traffic stays on previous revision]
```

| Event | `verify` | `image` | `deploy` |
|---|---|---|---|
| `pull_request` → `main` | ✅ | — | — |
| `push` to `main` (merge) | ✅ | ✅ | ✅ |
| `workflow_dispatch` on `main` | ✅ | ✅ | ✅ (redeploy the current `main`) |
| `workflow_dispatch` on another branch | ✅ | — | — |

**Concurrency.** Pull requests cancel their own superseded runs. Runs on `main` *queue* (`cancel-in-progress: false`), so a deployment that has already created a revision is never interrupted halfway through a traffic shift.

---

## 3. Job-by-job walkthrough

### 3.1 `verify` — fast feedback, zero credentials

| Step | Why |
|---|---|
| `actions/checkout` with `persist-credentials: false` | The `GITHUB_TOKEN` is not left in `.git/config` for later steps to read. |
| `actions/setup-node` with `node-version-file: .nvmrc` and `cache: npm` | One source of truth for the Node version (developers and CI read the same file); the npm download cache is keyed on `package-lock.json`. |
| `npm ci --ignore-scripts` | Exact lockfile install; dependency `postinstall` hooks never execute in CI. |
| `npm run lint` · `typecheck` · `test` | Your project's own scripts: the pipeline stays generic and developers can run the same commands locally. |

The job has `contents: read` and nothing else. It runs on fork PRs safely.

### 3.2 `image` — build once

Runs only for `main`. It authenticates to Google Cloud with **Workload Identity Federation**: GitHub issues a short-lived OIDC token for this run, Google exchanges it for a one-hour access token for the deploy service account. That token logs Docker into Artifact Registry.

- The image is tagged with the commit SHA for humans, but what leaves the job is the **digest** (`…@sha256:…`). Tags can be moved; digests cannot.
- `cache-from/cache-to: type=gha` stores BuildKit layers in the Actions cache. A typical code-only change rebuilds one layer.
- Artifact Registry, not GHCR: Cloud Run pulls from Artifact Registry (or Docker Hub) natively; other registries need a remote-repository proxy.

### 3.3 `deploy` — dark launch, test, then shift

```text
deploy-cloudrun (no_traffic: true, tag: candidate)
        │   new revision exists, 0 % traffic,
        │   reachable at https://candidate---<service>-<hash>.run.app
        ▼
scripts/smoke-test.sh <candidate URL>      GET /healthz → 200, GET / → 2xx/3xx (with retries)
        │ pass                    │ fail
        ▼                         ▼
update-traffic REVISION=100       job fails, production untouched
```

- **Why not "deploy, then roll back"?** Rolling back still serves the bad revision to real users between deploy and detection. Here the bad revision never receives public traffic.
- **Traffic goes to a named revision** (`--to-revisions <name>=100`), not "latest". If anything else created a revision in the meantime, it is not accidentally promoted.
- The `production` **environment** records every deployment (visible under *Deployments*) and is where you will later add reviewers or wait timers without touching YAML.
- A **job summary** lists the image digest and revision even when the job fails.

---

## 4. Security model

| Concern | Control in this pipeline |
|---|---|
| Stolen cloud credentials | None exist. OIDC tokens live minutes; the Workload Identity provider only trusts this repository (attribute condition, §6). |
| Over-privileged `GITHUB_TOKEN` | `permissions: {}` at the top; each job opts in (`contents: read`, `id-token: write` only where needed). |
| Compromised action release | Every action is pinned to a 40-character commit SHA, with the version in a comment. Dependabot updates both. |
| Malicious dependency install script | `npm ci --ignore-scripts` in CI and in the Dockerfile. |
| Fork PR exfiltration | Forks only reach `verify`, which has no secrets and no OIDC permission. |
| Script injection | Step outputs reach shell scripts through `env:`, never by `${{ }}` interpolation inside `run:`. |
| Runtime privilege | Distroless, non-root base image; Cloud Run runs it as a dedicated runtime service account with only the roles the app needs. |

This is a DevOps pipeline, not a security pipeline: it has no SAST or dependency scanning. Pair it with [DevSecOps — Startup](../../devsecops/startup/README.md), which adds those for the same team size at no cost.

---

## 5. Repository contract

The workflow assumes your repository provides:

| Item | Expectation |
|---|---|
| `.nvmrc` | Node major version, e.g. `24` |
| `package.json` scripts | `lint`, `typecheck`, `test`, `build` (build writes `dist/server.js`) |
| `package-lock.json` | Committed; `npm ci` refuses to run without it |
| HTTP service | Listens on `$PORT`; `GET /healthz` returns 200 without auth |
| `Dockerfile` | The one in this folder works as is for the layout above |

---

## 6. One-time setup

### 6.1 Google Cloud

```bash
PROJECT_ID=my-project
REGION=northamerica-northeast1
REPO=OWNER/REPOSITORY            # GitHub repository allowed to deploy
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')

gcloud artifacts repositories create apps --repository-format=docker --location="$REGION"

gcloud iam service-accounts create gha-deployer
gcloud iam service-accounts create web-runtime     # identity the service runs as

DEPLOYER=gha-deployer@${PROJECT_ID}.iam.gserviceaccount.com
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${DEPLOYER}" --role=roles/run.developer
gcloud artifacts repositories add-iam-policy-binding apps --location="$REGION" \
  --member="serviceAccount:${DEPLOYER}" --role=roles/artifactregistry.writer
gcloud iam service-accounts add-iam-policy-binding "web-runtime@${PROJECT_ID}.iam.gserviceaccount.com" \
  --member="serviceAccount:${DEPLOYER}" --role=roles/iam.serviceAccountUser

gcloud iam workload-identity-pools create github --location=global
gcloud iam workload-identity-pools providers create-oidc github \
  --location=global --workload-identity-pool=github \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping='google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref' \
  --attribute-condition="assertion.repository == '${REPO}' && assertion.ref == 'refs/heads/main'"

gcloud iam service-accounts add-iam-policy-binding "$DEPLOYER" --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository/${REPO}"
```

The attribute condition is the important line: tokens from any other repository, or from any branch other than `main`, are rejected by Google before a service account is even considered.

### 6.2 GitHub repository variables

*Settings → Secrets and variables → Actions → Variables*. These are identifiers, not secrets.

| Variable | Example |
|---|---|
| `GCP_PROJECT_ID` | `my-project` |
| `GCP_REGION` | `northamerica-northeast1` |
| `GAR_REPOSITORY` | `apps` |
| `CLOUD_RUN_SERVICE` | `web` |
| `GCP_WIF_PROVIDER` | `projects/123456789/locations/global/workloadIdentityPools/github/providers/github` |
| `GCP_DEPLOY_SA` | `gha-deployer@my-project.iam.gserviceaccount.com` |
| `CLOUD_RUN_RUNTIME_SA` | `web-runtime@my-project.iam.gserviceaccount.com` |

### 6.3 First deployment

`no_traffic` requires an existing service. Create it once, by hand or from your IaC, e.g. `gcloud run deploy web --image=us-docker.pkg.dev/cloudrun/container/hello --region=$REGION --allow-unauthenticated`. Every deployment after that goes through the pipeline.

### 6.4 Branch protection

Ruleset on `main`: require a pull request, require the **`verify`** status check, block force pushes.

---

## 7. Operating it

| Situation | What happens / what to do |
|---|---|
| Smoke test fails | The job fails; production still serves the previous revision. The candidate revision stays at 0 % for inspection (logs in Cloud Run). Fix forward with a new PR. |
| Bad release discovered later | `gcloud run services update-traffic web --region=$REGION --to-revisions=<previous-revision>=100` — seconds, no rebuild. |
| Redeploy without a code change | *Actions → ci-cd → Run workflow* on `main`. |
| Revisions pile up | Cloud Run keeps them at no cost while they have no traffic; prune old ones occasionally. |
| Smoke test needs auth | If the service requires IAM, mint an ID token (`google-github-actions/auth` with `token_format: id_token`) and pass it as `SMOKE_BEARER_TOKEN`. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| One workflow file | Separate CI and CD workflows | One place to read; split at Scale-up when deploy logic is shared. |
| Dark launch + traffic shift | Deploy then roll back | The faulty revision never serves users. |
| Cloud Run | Kubernetes (GKE, EKS) | No cluster to patch or upgrade; per-revision traffic control built in. |
| Digest, not tag | `:latest` or `:sha` tag | Immutable: what was tested is what serves. |
| Variables, not secrets, for IDs | Everything in secrets | Identifiers aren't sensitive; secrets hide useful values from logs and reviewers. |
| No staging | Staging environment | The candidate revision gives a production-identical test at zero standing cost. |

---

## 9. When to move to the next tier

Move to [Scale-up](../scaleup/README.md) when one of these becomes true:

- Two or more teams deploy, and you need **staging** plus a **required approval** for production.
- Tests need **real services** (Postgres, Redis) rather than mocks.
- You run on **Kubernetes** and need manifests validated before they reach a cluster.
- Several repositories would copy this deploy logic: that is when **reusable workflows** pay for themselves.

---

## 10. Validation and known limitations

**Validated statically:** `actionlint` 1.7.12 (with `shellcheck` 0.11.0 on every `run:` block), `zizmor` 1.33.1 offline audit, every `uses:` checked for a full commit SHA by this site's build, and `scripts/smoke-test.sh` exercised against a local stub server (pass and fail paths).

**Not executed end to end:** running it needs a Google Cloud project. Treat it as a reviewed reference, not a tested product.

**Limitations:**

- The first deployment of a new service is manual (§6.3).
- The smoke test proves the revision starts and answers; it is not a functional test suite.
- zizmor's `self-repository` audit is disabled in this catalogue's lint configuration: GitHub's newer `$/` syntax for local `uses:` is not yet understood by actionlint, and actionlint's reusable-workflow checks were judged more valuable. Not relevant to this single-file pipeline, mentioned for consistency.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ci-cd.yml`](./.github/workflows/ci-cd.yml) | The pipeline |
| [`scripts/smoke-test.sh`](./scripts/smoke-test.sh) | Health and root checks with retries |
| [`Dockerfile`](./Dockerfile) | Multi-stage build, digest-pinned bases, distroless non-root runtime |
| [`.dockerignore`](./.dockerignore) | Keeps `.git`, `.env*` and build output out of the context |
| [`.github/dependabot.yml`](./.github/dependabot.yml) | Weekly grouped updates for npm, actions and base images, with a 7-day cooldown |
