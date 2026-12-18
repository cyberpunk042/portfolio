# DevOps — Scale-up: build once, promote through staging to an approved production

> **Size:** 15–150 engineers, several teams sharing a platform.
> **Goal:** the bytes that passed staging are the bytes that reach production, and production changes need a second pair of eyes.
> **Platform:** GitHub Actions → Amazon ECR → Amazon EKS with Helm 4, authenticated with OIDC (no stored keys).

What changes from [Startup](../startup/README.md): CI and release split into two workflows, deployment logic moves into a reusable workflow, a staging environment and a production approval appear, tests run against real services, Kubernetes manifests are validated before any cluster sees them, and every image carries signed build provenance.

---

## 1. Who this is for

| Signal | Why it calls for this tier |
|---|---|
| More than one team merges to the same service | A human approval before production becomes a cheap insurance policy |
| You run Kubernetes | Manifests can be wrong in ways unit tests never see |
| Tests mock the database and still miss migration bugs | Integration tests need a real PostgreSQL |
| Customers or auditors ask "what exactly is running?" | Build provenance answers with a signed statement, not a wiki page |

Still intentionally out of scope (see [Enterprise](../enterprise/README.md)): merge queue, monorepo affected builds, GitOps, change tickets and freeze windows.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  subgraph PR[pull_request → ci.yml]
    S[static] --> OK[ci-ok]
    T[test ×2 Node] --> OK
    IT[integration + PostgreSQL] --> OK
    MF[manifests helm+kubeconform] --> OK
  end
  subgraph REL[push main → release.yml]
    CI[ci.yml] --> B[build · push · attest] --> ST[staging] --> AP{{approval}} --> PROD[production]
  end
```

| Event | `ci.yml` | `build` | `staging` | `production` |
|---|---|---|---|---|
| `pull_request` | ✅ (`ci-ok` required) | — | — | — |
| `push` to `main` | ✅ (called by release) | ✅ | ✅ automatic | ⏸ waits for a reviewer |
| `workflow_dispatch` on `main` | ✅ | ✅ | ✅ | ⏸ |

**Concurrency.** Pull-request runs cancel superseded commits. Releases queue (`cancel-in-progress: false`). Each environment also has its own group (`deploy-<environment>`), so two releases can never deploy to the same environment at once, and staging can move ahead while production waits for approval.

---

## 3. Job-by-job walkthrough

### 3.1 `ci.yml` — one definition, two callers

`ci.yml` triggers on `pull_request` **and** `workflow_call`. `release.yml` calls it first, so main is guarded by exactly the same checks as pull requests; there is no second copy to drift.

| Job | What | Why it exists at this tier |
|---|---|---|
| `static` | `npm run lint`, `npm run typecheck` | Once only: neither depends on the Node version. |
| `test` (matrix) | `npm test` on Node 22 and 24, `fail-fast: false` | Several services on different Node majors; an upgrade is tested before it is needed. |
| `integration` | PostgreSQL 18.7 **service container**, `db:migrate`, `test:integration` | Migrations and SQL are tested against the real engine. The password is a throw-away value for a container that exists only for this job. |
| `manifests` | `helm lint --strict` + `helm template \| kubeconform -strict` per environment | Catches unknown fields, wrong types and bad templates for **each** values file. |
| `ci-ok` | Aggregates all four with `if: always()` | Branch protection requires one stable name; adding a job later never means editing rulesets. |

`kubeconform` is downloaded from its GitHub release and verified against a pinned SHA-256 before use, the same pattern the enterprise DevSecOps pipeline uses for its scanner binaries.

**Why PostgreSQL 18.7, not 19.0?** Test against the major version production runs. Managed services such as RDS usually offer a new major months after its `.0` release.

### 3.2 `build` — once, with provenance

1. Assumes `AWS_BUILD_ROLE_ARN` through OIDC (a role that can push to ECR and nothing else).
2. Logs into ECR (`docker/login-action` detects ECR and uses those credentials).
3. Builds and pushes `…:<commit-sha>`, keeps the **digest**.
4. `actions/attest-build-provenance` creates a **signed SLSA provenance** statement for that digest (repository, commit, workflow, runner) and pushes it next to the image.

Anyone can then verify where an image came from:

```bash
gh attestation verify oci://123456789012.dkr.ecr.ca-central-1.amazonaws.com/web@sha256:… --repo OWNER/REPO
```

### 3.3 `staging` and `production` — the same reusable workflow

Both jobs call [`_deploy.yml`](./.github/workflows/_deploy.yml) with the **same digest**. Differences live entirely in GitHub environment settings and in `deploy/helm/values-<environment>.yaml`:

| Setting | `staging` | `production` |
|---|---|---|
| Protection rule | none (or branch policy `main`) | **required reviewers**, branch policy `main` |
| `AWS_DEPLOY_ROLE_ARN` | role limited to the staging cluster | role limited to the production cluster |
| `EKS_CLUSTER`, `APP_URL` | staging values | production values |
| Helm values | 1 replica, debug logs | 3 replicas, PDB, larger requests |

Inside `_deploy.yml`:

```text
validate inputs (digest format, values file exists)
helm upgrade --install --rollback-on-failure --wait=watcher --cleanup-on-fail --timeout 10m
   └─ pods not Ready in time → Helm restores the previous release itself
helm test --logs                (curl pod → Service → /healthz from inside the cluster)
   └─ failure → helm rollback --wait=watcher, job fails
diagnostics on failure          (pods, recent events)
summary                         (image@digest, cluster, namespace, release)
```

Helm 4 notes: `--atomic` from Helm 3 is now `--rollback-on-failure`, and `--wait` takes a strategy. `watcher` uses kstatus to follow resources until they are ready; without `--wait`, Helm 4 only waits for hooks.

### 3.4 The Helm chart

[`deploy/helm/app`](./deploy/helm/app) is small on purpose:

- **Digest-only images.** `_helpers.tpl` refuses to render without `image.digest`, or with one that doesn't start with `sha256:`.
- **Zero-downtime rollout.** `maxUnavailable: 0`, readiness probe on `/healthz`, PodDisruptionBudget when there is more than one replica.
- **Hardened pods.** Non-root, `RuntimeDefault` seccomp, read-only root filesystem, all capabilities dropped, no service-account token mounted.
- **`helm test` hook.** A digest-pinned `curl` pod checks the Service from inside the cluster.

---

## 4. Security model

| Concern | Control |
|---|---|
| Long-lived cloud keys | None. Separate IAM roles for build (ECR push) and for each environment (EKS deploy), assumed through OIDC. |
| Staging credentials reaching production | Each role's trust policy is pinned to its GitHub environment (`sub` = `repo:OWNER/REPO:environment:production`), so only a job running in that environment can assume it. |
| Unreviewed production change | `production` environment requires a reviewer. Configure *Prevent self-review* so the author of a change can't approve it. |
| Tampered or substituted image | Deploy by digest; signed provenance links the digest to this repository and commit. |
| Compromised actions / dependencies | SHA-pinned actions, checksum-verified binaries, `npm ci --ignore-scripts`, Dependabot with a cooldown. |
| Fork PRs | Only `ci.yml` runs on PRs, with `contents: read` and no OIDC permission. |

Example trust policy for the production deploy role:

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:OWNER/REPO:environment:production"
    }
  }
}
```

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| `.nvmrc`, `package-lock.json` | As in Startup |
| `package.json` scripts | `lint`, `typecheck`, `test`, `build`, `db:migrate`, `test:integration` (reads `DATABASE_URL`) |
| HTTP service | Listens on `$PORT`, `GET /healthz` returns 200 when ready |
| `deploy/helm/app` | This chart (or yours, if it accepts `image.repository` and `image.digest`) |
| `deploy/helm/values-<environment>.yaml` | One per GitHub environment name |

---

## 6. One-time setup

1. **AWS**
   - Create the GitHub OIDC identity provider.
   - Create three roles:
     - `build`: `ecr:PutImage` and related actions on one repository;
     - `deploy-staging`: EKS access to the staging cluster only;
     - `deploy-production`: EKS access to the production cluster only.
   - Map each deploy role to a namespace-scoped Kubernetes role with an EKS access entry.
   - Create the `app` namespace on each cluster; the deploy role is scoped to it and cannot create namespaces.
   - All of the above, as Terraform: [DevOps · Scale-up infrastructure](../../../infrastructure/devops/scaleup/README.md).
2. **GitHub environments** (*Settings → Environments*):
   - `staging`: deployment branch policy `main`.
   - `production`: deployment branch policy `main`, **required reviewers**, *Prevent self-review*.
3. **Variables**
   - Repository level: `AWS_REGION`, `AWS_BUILD_ROLE_ARN`, `ECR_REGISTRY` (e.g. `123456789012.dkr.ecr.ca-central-1.amazonaws.com`) and `ECR_REPOSITORY`.
   - Per environment: `AWS_DEPLOY_ROLE_ARN`, `EKS_CLUSTER` and `APP_URL`.
4. **Ruleset on `main`**: require a pull request with one approval, and require the `ci-ok` check.

---

## 7. Operating it

| Situation | What happens / what to do |
|---|---|
| Pods never become Ready | Helm rolls back automatically (`--rollback-on-failure`); job fails with pod and event diagnostics. |
| Pods Ready but `/healthz` fails from inside the cluster | `helm test` fails → explicit `helm rollback`; job fails. |
| Staging is fine, production approval pending | Production job waits (up to 30 days). A newer release run waits in the `release-main` group; GitHub keeps only the *newest* pending run, so intermediate releases are superseded, not deployed. Reject the old approval to let the newest proceed. |
| Roll back production manually | `helm rollback app -n app` (previous revision) or re-run an older successful `release` run's *production* job, which redeploys that run's digest. |
| First install fails | `--rollback-on-failure` uninstalls the failed first release; the `helm rollback` step has nothing to roll back to and reports that. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| `ci.yml` reused by `release.yml` | `workflow_run` trigger | `workflow_run` runs with the default branch's context and is a common source of privilege confusion; a direct call is explicit and type-checked by actionlint. |
| Reusable `_deploy.yml` | Copy-paste per environment | One reviewed deploy path; environments differ only by settings. |
| Helm with `helm test` | Raw `kubectl apply` | Release history, atomic rollback and a built-in post-deploy hook. |
| Push from CI (Helm) | GitOps (Argo CD) | One cluster per environment and few services: push is simpler to operate. GitOps arrives at [Enterprise](../enterprise/README.md). |
| Approval on the environment | Manual `workflow_dispatch` for production | Approval keeps the digest link to the build and records who approved. |

---

## 9. When to move to the next tier

- Many services in one repository and CI time grows with every new one → **affected-only builds**.
- `main` breaks because two individually green PRs conflict → **merge queue**.
- Auditors require a **change record** and **freeze windows**, or you need deployment metrics (DORA).
- More clusters than people want to give CI credentials for → **GitOps** (pull-based delivery).

---

## 10. Validation and known limitations

**Validated statically:**

- `actionlint` 1.7.12 run on an isolated copy of this folder. Its reusable-workflow contract checks were confirmed working with a deliberately wrong input name.
- `shellcheck` 0.11.0 and `zizmor` 1.33.1 (offline).
- Every `uses:` is SHA-pinned.
- The Helm chart was rendered with Helm v4.3.3 and validated by kubeconform v0.8.0 against the Kubernetes 1.36 strict schemas, for both environments.
- Negative checks confirmed that a typo in a field fails kubeconform, and that a missing or non-`sha256:` digest fails rendering.

**Not executed end to end:** needs an AWS account with EKS.

**Limitations:**

- Postgres credentials in `ci.yml` are deliberately static and non-secret. Never reuse that pattern for anything reachable outside the job.
- `helm test` is a smoke test, not an end-to-end suite.
- Dependabot does not update image references inside Helm values (`smokeTest.image`). Bump that digest manually when you bump the Dockerfile bases.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ci.yml`](./.github/workflows/ci.yml) | PR checks; also called by release |
| [`.github/workflows/release.yml`](./.github/workflows/release.yml) | Build, attest, promote |
| [`.github/workflows/_deploy.yml`](./.github/workflows/_deploy.yml) | Reusable Helm deployment with rollback and smoke test |
| [`deploy/helm/app/`](./deploy/helm/app/Chart.yaml) | Hardened chart, digest-only images, `helm test` hook |
| [`deploy/helm/values-staging.yaml`](./deploy/helm/values-staging.yaml), [`values-production.yaml`](./deploy/helm/values-production.yaml) | Environment overrides |
| [`scripts/validate-manifests.sh`](./scripts/validate-manifests.sh) | `helm lint` + `kubeconform` for every environment, locally or in CI |
| [`Dockerfile`](./Dockerfile), [`.dockerignore`](./.dockerignore), [`.github/dependabot.yml`](./.github/dependabot.yml) | As in Startup |
