# DevOps — Enterprise: monorepo delivery with a merge queue, GitOps and change control

**What this is.** The delivery automation for a large organisation: many teams, many services in one repository (a monorepo), and rules about who may change production and when. It tests only the services a change touches, and merges through a queue so `main` always works. The pipeline never reaches a cluster directly: it writes the new version into a Git repository, and Argo CD, running next to the clusters, applies it. Production changes need a change ticket, an approval, and must fall outside any change freeze.

**The problem it solves.** At this size, three things break the [Scale-up](../scaleup/README.md) approach. Testing every service on every change becomes slow and expensive. Two changes that each pass on their own can still break `main` once both are merged. And auditors ask who approved each production change, under which ticket, and whether it happened during a freeze; holding production cluster credentials in CI also becomes a risk nobody wants to own.

**How it works**, in four steps:

1. **Find what changed.** A script compares the change with `main` and lists the services it touches. Only those services are linted, tested and built. A change to shared code tests every service.
2. **Merge through a queue.** An approved pull request joins the merge queue. GitHub combines it with `main` and the requests ahead of it, runs the checks on that exact combination, and merges only if they pass.
3. **Release to staging.** On `main`, each changed service is built once and pushed to Amazon ECR with a signed record of how it was built. The pipeline then writes the new image digest into the staging folder of a separate deployment repository (the GitOps repository) in one commit. Argo CD sees the commit and updates staging.
4. **Promote to production.** Someone starts `promote.yml` for one service with a change ticket. It checks the ticket format and the freeze calendar (a declared emergency skips the calendar), waits for a reviewer other than the requester, checks the calendar again, then copies the digest running in staging into the production folder. Nothing is rebuilt.

**What you need:**

- Amazon Web Services (AWS) accounts with Amazon EKS clusters running Argo CD;
- a separate GitOps repository, and a GitHub App that may write to it;
- a freeze calendar, and a one-time setup of rulesets and environments (§6).

The [infrastructure stack](../../../infrastructure/devops/enterprise/README.md) creates most of it.

**What you get:**

- CI time that grows with the size of the change, not of the repository;
- a `main` that never breaks from two green pull requests;
- no cluster credentials in CI;
- every production change traceable to a ticket, an approver and a Git commit.

> **Size:** 150+ engineers, many services, a platform team, audit and change-management obligations.
> **Goal:**
> - CI cost grows with the size of a *change*, not the size of the repository.
> - `main` is never broken by two pull requests that each passed on their own.
> - CI never holds cluster credentials.
> - Every production change is traceable to a ticket, an approver and a Git commit.
>
> **Platform:** GitHub Actions (merge queue) → Amazon ECR → GitOps repository → Argo CD.

What changes from [Scale-up](../scaleup/README.md):
- **Many services in one repository**, built only when affected.
- **A merge queue.**
- **Pull-based delivery:** CI writes to Git, and Argo CD applies it.
- **Production promotion is a separate, ticketed and approved workflow** that respects a freeze calendar.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what runs, and when | §2 |
| Understand each workflow step by step | §3 (3.1 to 3.6) |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/devops/enterprise/TUTORIAL.md) |
| Run it day to day, including emergencies | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed. Here, the workflow `ci.yml`. |
| Monorepo | One Git repository holding many services (`services/*`) and the code they share (`libs/*`). |
| Affected services | The services a change touches, listed by [`scripts/affected-services.sh`](./scripts/affected-services.sh). Only these are tested and built. |
| BASE (the base commit), HEAD (the head commit) | The two commits the affected-services script compares: what the change starts from, and what it ends at. Which commits these are depends on the event (§3.1). |
| Matrix | One job run once per value in a list. Here, once per affected service. |
| Reusable workflow | A workflow other workflows call, like a function. [`_service-ci.yml`](./.github/workflows/_service-ci.yml) is called once per affected service. |
| Merge queue, `merge_group` | A GitHub feature that tests approved pull requests combined with `main` and with each other before merging them. `merge_group` is the event it sends to start those checks. |
| Ruleset, CODEOWNERS (the code owners file) | A ruleset is a set of GitHub rules on a branch, such as “require the merge queue”. The CODEOWNERS file names the team that must approve changes to each path. |
| Container image, digest | The application packaged to run anywhere, and its fingerprint (`sha256:…`). A digest names exactly one build; a tag can be moved. |
| Amazon ECR (Elastic Container Registry) | AWS's storage for container images. |
| Provenance, SLSA (Supply-chain Levels for Software Artifacts) | A signed statement saying which repository, commit and workflow built an image. SLSA is the framework that defines it. |
| GitOps, GitOps repository | Running deployments from a Git repository: the repository says what should run, and a tool in the cluster makes it so. Here, a separate repository whose layout is shown in [`gitops-repo/`](./gitops-repo/argocd/applicationset.yaml). |
| Argo CD, ApplicationSet | Argo CD is the tool that reads the GitOps repository and applies it to a cluster. An ApplicationSet tells it which folders to deploy, one application per service. |
| Kustomize, base, overlay | Kustomize assembles Kubernetes files. The base holds what every environment shares; an overlay (`staging`, `production`) adds what differs, including the image digest. |
| Kubernetes, Amazon EKS (Elastic Kubernetes Service) | Kubernetes runs containers across a group of machines (a cluster). EKS is AWS's managed Kubernetes; Argo CD runs on it as a managed capability. |
| CRD (CustomResourceDefinition) | A new kind of Kubernetes object added by a tool. `ApplicationSet` is one, added by Argo CD. |
| GitHub App installation token | A short-lived token (one hour) for a GitHub App installed on chosen repositories. Here, the only credential that can write to the GitOps repository. |
| OIDC (OpenID Connect) | The standard GitHub uses to give each run a signed, short-lived token. AWS exchanges it for temporary credentials, so no AWS key is stored. |
| GitHub environment | A named target (`staging`, `production`) with its own settings: required reviewers, *Prevent self-review*, allowed branches. Each run in one is recorded as a GitHub *Deployment*. |
| Change ticket, ITSM (IT service management) | A change ticket is the record, in a tool such as ServiceNow or Jira Service Management, that a production change was requested and accepted. ITSM is the name for that kind of tool. |
| Freeze window, TSV (tab-separated values) | A period when production changes are not allowed, such as a holiday sale. The calendar is [`deploy/change-freezes.tsv`](./deploy/change-freezes.tsv), a text table with tabs between columns. |
| DORA (DevOps Research and Assessment) metrics | Four measures of delivery: how often you deploy, how long a change takes to reach production, how often a deployment fails, and how fast you recover (§3.5). |
| MLOps (machine-learning operations) | The same delivery practices applied to machine-learning models; mentioned in §9 for its canary pattern. |
| CVE (Common Vulnerabilities and Exposures) | The usual identifier of a published vulnerability. |
| UTC (Coordinated Universal Time) | The time zone of the freeze calendar. |

---

## 1. Who this is for

| Signal | Answer in this tier |
|---|---|
| CI takes 40 minutes because every service builds on every PR | `scripts/affected-services.sh` → matrix over changed services only |
| Two green PRs merged back to back and broke `main` | Merge queue: CI runs on *main + queued PRs* before anything lands |
| Security won't give CI admin access to 12 clusters | GitOps: CI's only write access is one Git repository; clusters pull |
| Auditors ask "who approved this production change, under which ticket?" | `promote.yml`: ticket input, environment approval, structured commit in the GitOps repo |
| "No deploys during year-end" lives in an email | `deploy/change-freezes.tsv`, enforced before *and after* approval |

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  subgraph CI[ci.yml · pull_request + merge_group]
    C[changes] --> S["service × N<br/>(_service-ci.yml)"] --> G[ci-gate]
  end
  subgraph REL[release.yml · push main]
    C2[changes] --> B["build × N<br/>push + provenance"] --> GS[gitops-staging<br/>pin digests]
  end
  subgraph PRO[promote.yml · workflow_dispatch]
    V[validate<br/>ticket · freeze] --> AP{{approval}} --> P[promote<br/>freeze again · pin prod]
  end
  GS -->|commit| GIT[(GitOps repo)]
  P -->|commit| GIT
  GIT -->|pull| ARGO[Argo CD] --> K8S[(clusters)]
```

| Workflow | Trigger | Writes to |
|---|---|---|
| `ci.yml` | `pull_request`, `merge_group` | nothing (`contents: read`) |
| `release.yml` | `push` to `main` | ECR (OIDC role), GitOps repo `apps/*/overlays/staging` (App token) |
| `promote.yml` | `workflow_dispatch` (service, ticket, emergency) | GitOps repo `apps/<service>/overlays/production` (App token, after approval) |

---

## 3. Job-by-job walkthrough

### 3.1 Affected-service detection

[`scripts/affected-services.sh BASE HEAD`](./scripts/affected-services.sh) prints a JSON array of services, which becomes the job matrix.

| Changed path | Result |
|---|---|
| `services/api/**` | `["api"]` |
| `docs/**` only | `[]`: no service job runs, `ci-gate` still passes |
| `libs/**`, `tooling/**`, `.github/workflows/**`, `.nvmrc` | every service (shared code) |
| unknown or all-zero base (new branch, force-push) | every service (fail safe) |

| Event | BASE | HEAD |
|---|---|---|
| `pull_request` | `pull_request.base.sha` | `github.sha` (the test merge commit) |
| `merge_group` | `merge_group.base_sha` | `merge_group.head_sha` |
| `push` | `event.before` | `github.sha` |

It needs history but not file contents. The checkout uses `fetch-depth: 0` with `filter: blob:none`, a partial clone that stays fast on large repositories.

A plain script was chosen over a path-filter action: it behaves identically for all three events, it has no third-party dependency, and it runs on a laptop. It was exercised locally on six scenarios: one service, docs only, shared library, two services, zero base, unknown base.

### 3.2 `ci.yml` and the merge queue

- `service` calls [`_service-ci.yml`](./.github/workflows/_service-ci.yml) once per affected service.
  - It runs lint, type-check and tests with an npm cache keyed on that service's lockfile.
  - It builds the container image without pushing it, using a BuildKit cache scoped to the service.
- `ci-gate` is the only required check. It accepts `service: skipped` **only** when the affected list is genuinely `[]`, so a failed change-detection job can never look like "nothing to build".
- The `merge_group` trigger is what makes the merge queue work: GitHub creates a temporary branch containing `main` and the queued PRs, runs CI there, and merges only if `ci-gate` passes on that exact commit.

### 3.3 `release.yml` — build once, pin in staging

1. **build × N** (affected services only):
   - assume the AWS build role through OIDC;
   - push `<registry>/<service>:<sha>`;
   - attest SLSA provenance on the digest;
   - upload a one-line JSON record (`service`, `repository`, `digest`) as an artifact.

   Matrix legs can't return a map of outputs, so the records are the hand-off.
2. **gitops-staging**:
   - mints a **GitHub App installation token**, scoped to the GitOps repository with `contents: write`, valid for one hour;
   - for each record, runs [`scripts/set-image.sh`](./scripts/set-image.sh), which calls `kustomize edit set image` on the staging overlay and then renders it;
   - makes **one commit** for the whole release, carrying `Source-Commit:` and `Pipeline-Run:` trailers;
   - pushes, with up to three rebase-and-retry attempts if another release pushed first.

Argo CD watches the GitOps repository and applies the change. The job runs in the `staging` **environment** so GitHub records a deployment (§3.5).

### 3.4 `promote.yml` — ticketed, approved, freeze-aware

| Step | Detail |
|---|---|
| Inputs | `service`, `change-ticket` (`CHG` + 7 digits), `emergency` (boolean) |
| `validate` | Ticket format; service directory exists; **freeze check** (skipped only for `emergency`) |
| Approval | The `promote` job targets the `production` environment: required reviewers, *Prevent self-review*, branch policy `main` |
| Freeze, again | Approval can come hours later, possibly inside a freeze, so the check repeats after approval |
| Pin | Reads the digest **currently in staging** (by rendering the staging overlay) and pins it in production. Nothing is rebuilt. |
| Commit | `production: promote <service> (<ticket>)`, with `previous → new` digest and `Change-Ticket`, `Emergency`, `Requested-By` and `Approval-Run` trailers |
| Idempotent | Promoting a digest production already runs is a no-op, with no empty commit |

[`scripts/check-change-window.sh`](./scripts/check-change-window.sh) reads [`deploy/change-freezes.tsv`](./deploy/change-freezes.tsv) (`start`, `end` exclusive, `reason`, UTC). A malformed or missing calendar **fails closed** (exit 2): a freeze that can't be read must not silently allow changes. It was tested before, inside and at the exact end of a freeze, and with malformed and missing files.

The ticket check validates *format* only. To verify that the ticket exists and is approved, add a step that queries your ITSM API (ServiceNow, Jira Service Management) with a token stored in the `production` environment.

### 3.5 Deployment records and DORA

Both writing jobs run in GitHub **environments** (`staging`, `production`), so every release and promotion becomes a GitHub *Deployment* tied to a commit. That gives:

- **Deployment frequency:** count of successful `production` deployments.
- **Lead time for changes:** deployment time minus commit time of `Source-Commit`.
- **Change failure rate / time to restore:** pair the deployments with incidents, or with Argo CD's sync status.

The GitHub deployment means "Git was updated"; the cluster is in sync once Argo CD reports it. To make GitHub reflect the *cluster* state, configure Argo CD Notifications' GitHub service to post deployment statuses.

### 3.6 The GitOps repository

[`gitops-repo/`](./gitops-repo/argocd/applicationset.yaml) shows the expected layout of the separate deployments repository:

```text
apps/<service>/base/                 Deployment, Service (hardened pods, placeholder image "app-image")
apps/<service>/overlays/<env>/       namespace, replicas, images: [app-image → repo@digest]
argocd/applicationset.yaml           one Application per apps/*/overlays/production
```

- **Adding an overlay** is a directory in Git. A new **service** is also declared once on the platform side (its ECR repository, its namespace and Argo CD's permission to deploy there); in the [infrastructure stack](../../../infrastructure/devops/enterprise/README.md) that is one line in `services.yaml`.
- **Per-environment Argo CD instances** only match their own overlays, so the production instance never reads staging paths.
- **`selfHeal: true`** reverts manual drift back to what Git says.
- **Argo CD as the EKS managed capability** shapes the ApplicationSet:
  - `repoURL` goes through an AWS CodeConnections connection, so no Git credential is stored in the cluster;
  - the destination is the registered cluster's **name** (`in-cluster`), because the capability does not support `https://kubernetes.default.svc`;
  - there is no `CreateNamespace`: namespaces belong to the platform, and Argo CD can only edit inside `<service>-<environment>`.

  The infrastructure stack applies this ApplicationSet (one per environment); the file here shows what it produces.

Validated locally:
- Both overlays build with kustomize v5.8.3 and pass `kubeconform -strict` against the Kubernetes 1.36 schemas.
- The ApplicationSet passes `kubeconform -strict` (v0.8.0) against its CRD schema from the community CRD catalogue. A negative check (a misspelled field) fails as expected.

---

## 4. Security model

| Concern | Control |
|---|---|
| CI as a path into clusters | CI has **no** Kubernetes credentials. Clusters pull from Git. |
| Over-broad Git write access | GitHub App token: one repository, `contents: write`, one hour. The App's private key is a secret on the environments that use it. |
| Token left on disk | GitOps checkouts use `persist-credentials: false`; git gets the token through `gh auth setup-git` (a credential helper), so `.git/config` never contains it. zizmor in *auditor* mode reports no findings. |
| Who can change production | Only `promote.yml`'s `promote` job, behind required reviewers with self-review prevented. Protect the GitOps repository's `main` with a ruleset: only the App may push; humans go through PRs (the infrastructure stack's `shared/github` does this). |
| Supply chain | SHA-pinned actions; kustomize installed from its release with a pinned SHA-256; provenance on every image; Dependabot with a 7-day cooldown. |
| Injection | Workflow inputs reach shell only through `env:`; service names and digests are validated with strict regexes before use. |

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| `services/<name>/` | `package.json` (scripts `lint`, `typecheck`, `test`), `package-lock.json`, `Dockerfile` |
| `libs/`, `tooling/` | Shared code; any change rebuilds everything (edit `shared_paths` to taste) |
| `.nvmrc` | One Node version for the monorepo |
| GitOps repository | Layout of [`gitops-repo/`](./gitops-repo/argocd/applicationset.yaml); overlays use the image name `app-image` |
| ECR | One repository per service, named after the service |

---

## 6. One-time setup

1. **Ruleset on `main`**: require a merge queue, require the `ci-gate` check, and require one approval with CODEOWNERS.
2. **AWS**: an OIDC provider, plus `AWS_BUILD_ROLE_ARN`, a role that can push to ECR repositories under your service prefix.
3. **GitHub App**: give it *Contents: read & write* on the GitOps repository only, and install it there only.
   - Store `GITOPS_APP_CLIENT_ID` as a variable.
   - Store `GITOPS_APP_PRIVATE_KEY` as a secret on the `staging` and `production` environments.
4. **Variables**: `AWS_REGION`, `ECR_REGISTRY` and `GITOPS_REPOSITORY` (repository name only).
5. **Environments**:
   - `staging`: branch policy `main`.
   - `production`: branch policy `main`, required reviewers (a change-approver team), *Prevent self-review*.
6. **Argo CD**: one instance per environment, plus an ApplicationSet like the example per environment.

All of the above, except the App's private key, as Terraform: [DevOps · Enterprise infrastructure](../../../infrastructure/devops/enterprise/README.md). It sets up separate AWS accounts, private EKS clusters with Argo CD as a managed capability, the rulesets, the environments and the variables.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Roll back production | Revert the promotion commit in the GitOps repository; Argo CD syncs the previous digest. The commit message names it. |
| Urgent fix during a freeze | Run `promote` with `emergency: true` and an emergency ticket. Approval is still required; the commit records `Emergency: true`. |
| Release pushed to GitOps but Argo CD can't sync | Argo CD reports *Degraded/OutOfSync*; Git still shows the intent. Fix forward or revert the commit. |
| Rebuild everything (base image CVE) | Touch a shared path (e.g. bump `.nvmrc` or a file under `tooling/`), or temporarily widen `shared_paths`. |
| New service | Add `services/<name>/`, an ECR repository and `apps/<name>/` in the GitOps repository. No workflow change. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| GitOps (pull) | CI pushes with `helm upgrade` (Scale-up) | Cluster credentials stay in the cluster; Git is the audit log and the rollback. |
| Direct commit by the App | PR to the GitOps repo per release | Approval already happened (code review for staging, environment approval for production). A second PR adds latency without a new reviewer. Choose PRs if your auditors want the approval *in* the GitOps repo. |
| Promote what is in staging | Choose a digest by hand | The production digest has, by construction, been through staging. |
| Freeze calendar as a TSV in Git | ITSM-only calendar | Reviewed like code and testable offline. Sync it from your ITSM if it is the source of truth. |
| Script for affected services | Path-filter action | Same behaviour for PR, merge queue and push; no dependency; testable locally. |

---

## 9. Beyond this tier

- **Progressive delivery:** Argo Rollouts canary with automated analysis, the same pattern as the [MLOps Enterprise](../../mlops/enterprise/README.md) KServe canary.
- **Manifest validation in the GitOps repository:** run `kustomize build | kubeconform -strict` on every PR there; the [Scale-up](../scaleup/README.md) validation script is a starting point.
- **Security gates:** compose with [DevSecOps — Enterprise](../../devsecops/enterprise/README.md) by making its `security-gate` a second required check.

---

## 10. Validation and known limitations

**Validated:**

- `actionlint` 1.7.12 on an isolated copy, including reusable-workflow contracts.
- `shellcheck` 0.11.0.
- `zizmor` 1.33.1 offline, with no findings in either the default or the *auditor* persona.
- Every `uses:` is SHA-pinned.
- **The `run:` scripts of the staging-pin and production-promotion steps were extracted from the YAML and executed** against a local bare GitOps repository, with `gh` stubbed. Both commits were created with the expected author, message and trailers, and a repeated promotion was a no-op.
- The helper scripts were tested on the scenarios listed in §3.1 and §3.4.
- The kustomize overlays and the ApplicationSet were validated with kubeconform (§3.6).

**Not executed end to end:** needs AWS, a GitHub App, a merge-queue-enabled repository and Argo CD.

**Limitations:**

- Ticket validation is format-only (§3.4).
- In this pipeline, manifest validation is limited to "the overlay renders" (`kustomize build` inside `set-image.sh`). Full schema validation belongs in the GitOps repository's own CI (§9).
- `affected-services.sh` maps paths to services by directory. Cross-service dependencies that are not under `libs/` must be added to `shared_paths`.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ci.yml`](./.github/workflows/ci.yml) | PR + merge-queue CI, affected services only |
| [`.github/workflows/_service-ci.yml`](./.github/workflows/_service-ci.yml) | Reusable per-service CI owned by the platform team |
| [`.github/workflows/release.yml`](./.github/workflows/release.yml) | Build, attest, pin staging digests in GitOps |
| [`.github/workflows/promote.yml`](./.github/workflows/promote.yml) | Ticketed, approved, freeze-aware production promotion |
| [`scripts/affected-services.sh`](./scripts/affected-services.sh) | Changed paths → JSON list of services |
| [`scripts/check-change-window.sh`](./scripts/check-change-window.sh) | Freeze calendar check, fails closed |
| [`scripts/set-image.sh`](./scripts/set-image.sh) | Pin a digest in an overlay and prove it renders |
| [`scripts/install-kustomize.sh`](./scripts/install-kustomize.sh) | Pinned, checksum-verified kustomize |
| [`deploy/change-freezes.tsv`](./deploy/change-freezes.tsv) | Freeze calendar |
| [`gitops-repo/`](./gitops-repo/argocd/applicationset.yaml) | Example layout of the GitOps repository (base, overlays, ApplicationSet) |
| [`.github/dependabot.yml`](./.github/dependabot.yml) | Globbed npm/docker directories for every service, plus actions |
