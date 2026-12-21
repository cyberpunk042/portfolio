# DevOps — Startup: one workflow from pull request to production

**What this is.** A ready-to-copy automation file for a small team that runs one web application on Google Cloud. Every time someone proposes a change, it checks the code. Every time a change is accepted, it packages the application and puts it live. Nobody runs a command by hand.

**The problem it solves.** Without it, someone builds and deploys from their own laptop. That is slow and easy to get wrong, it needs a cloud password saved somewhere, and a broken release reaches users before anyone notices.

**How it works**, in four steps:

1. **Check.** On every pull request (a proposed change), GitHub runs the project's lint, type checks and tests. A change that fails them cannot be merged.
2. **Package.** When the change is merged into `main`, the workflow builds a container image: the application and everything it needs to run, in one unit.
3. **Try the new version without users.** It starts that image on Cloud Run, Google's service for running containers, but sends it no traffic. A short smoke test calls it on a separate address.
4. **Switch over.** Only if the test passes does all traffic move to the new version. If it fails, users stay on the previous version and the run is marked as failed.

No password or key is stored anywhere. GitHub proves to Google which repository and branch is asking, and Google answers with credentials that expire within the hour (§3.2).

**What you need:** a GitHub repository with a Node.js web service, a Google Cloud project, and a one-time setup (§6). **What you get:** every merge to `main` is live within minutes, and a version that fails its checks never serves users.

> **Size:** 1–15 engineers, one product, no platform team.
> **Runs on:** GitHub Actions. **Deploys to:** Google Cloud Run.

Everything happens in one file, [`.github/workflows/ci-cd.yml`](./.github/workflows/ci-cd.yml). It is deliberately plain: three jobs, nothing shared with other files, nothing a new hire cannot read in five minutes.

### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what runs, and when | §2 |
| Understand each step and why it is there | §3 |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/devops/startup/TUTORIAL.md) |
| Run it day to day | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| CI (continuous integration) | Checking every change automatically as soon as it is proposed. Here, the `verify` job. |
| Workflow, pipeline | The automation itself: a YAML file in `.github/workflows/` that GitHub Actions runs when something happens, such as a pull request or a merge. |
| Job | One part of the workflow, run on its own fresh virtual machine. This workflow has three: `verify`, `image` and `deploy`. |
| Pull request (PR) | A proposed change to `main`, reviewed before it is merged. |
| Container image | The application packaged with its runtime and libraries, so it runs the same everywhere. Built from the [`Dockerfile`](./Dockerfile). |
| Digest | An image's fingerprint (`sha256:…`). It changes if a single byte changes, so it names exactly one build. A tag such as `v2` can be moved to another build; a digest cannot. |
| Artifact Registry | Google Cloud's storage for container images. |
| Cloud Run | Google Cloud's service that runs a container and gives it a web address, with no servers to manage. |
| Revision | One deployed version of the service on Cloud Run. Several can exist side by side; you choose which one receives traffic. |
| Smoke test | A quick check that a new version starts and answers, run before users reach it ([`scripts/smoke-test.sh`](./scripts/smoke-test.sh)). |
| OIDC (OpenID Connect) | The standard GitHub uses to hand each workflow run a signed token, valid for minutes, stating which repository and branch the run comes from. |
| Workload Identity Federation | The Google Cloud feature that checks that GitHub token and exchanges it for temporary Google credentials. No long-lived key is ever created. |
| Service account | A Google Cloud identity for software rather than a person. Here `gha-deployer` deploys, and `web-runtime` is the identity the application runs as. |
| Pinned to a commit SHA | Each third-party action is referenced by the exact commit it was published from (a 40-character SHA), not by a version name its author could later point elsewhere. |
| Dependabot | GitHub's bot that opens pull requests to update dependencies. |
| GKE (Google Kubernetes Engine), EKS (Elastic Kubernetes Service) | Google's and Amazon's managed Kubernetes, mentioned as the alternative to Cloud Run (§8). |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A small team shipping one service | You deploy from `main` several times a day and want it automatic | You need a staging environment, a human approval, or several services (→ [Scale-up](../scaleup/README.md)) |
| A solo founder, or the first DevOps hire | You want production-grade safety without running Kubernetes | Integration tests need real databases, or an auditor asks *who approved what* |

What this tier deliberately **does not** have, and why:

- **No staging environment** (a second copy of production for testing). At this size, a staging copy mostly drifts away from production and costs money. Instead, the new version is tested in production itself, before it receives any traffic (§3.3).
- **No manual approval after merge.** Review happens on the pull request. A second gate after merge slows every release and rarely catches anything the review missed.
- **No Kubernetes.** Cloud Run already keeps every version, splits traffic between them and scales to zero, with no cluster to operate.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  PR[pull_request] --> V[verify]
  M[push to main] --> V --> I[image<br/>build + push by digest] --> D[deploy<br/>candidate · smoke · shift]
  D -->|smoke fails| X[traffic stays on previous revision]
```

Which jobs run depends on what started the workflow:

| Event | `verify` | `image` | `deploy` |
|---|---|---|---|
| A pull request towards `main` | ✅ | — | — |
| A merge into `main` | ✅ | ✅ | ✅ |
| Started by hand (*Run workflow*) on `main` | ✅ | ✅ | ✅ (deploys the current `main` again) |
| Started by hand on another branch | ✅ | — | — |

**One run at a time.** When a pull request gets a new commit, its older, unfinished run is cancelled: only the latest commit matters. Runs on `main` wait in line instead (`cancel-in-progress: false`). Cancelling a deployment halfway through moving traffic could leave the service in between two versions.

---

## 3. Job-by-job walkthrough

### 3.1 `verify` — fast feedback, no credentials

| Step | Why |
|---|---|
| `actions/checkout` with `persist-credentials: false` | By default, checkout saves GitHub's access token (`GITHUB_TOKEN`) in the repository's Git settings, where any later step could read it. This turns that off. |
| `actions/setup-node` with `node-version-file: .nvmrc` and `cache: npm` | Developers and CI read the Node.js version from the same file, so they never disagree. Downloaded packages are cached, and the cache is reused until `package-lock.json` changes. |
| `npm ci --ignore-scripts` | Installs exactly the versions in the lockfile. `--ignore-scripts` stops packages from running their own install scripts, a common way for a malicious package to run code. |
| `npm run lint` · `typecheck` · `test` | Your project's own commands. The pipeline stays generic, and developers can run the same commands on their machine. |

The job may read the repository and nothing else. That is why it can run safely on pull requests from forks (copies of the repository owned by outside contributors).

### 3.2 `image` — build once

This job runs only for `main`. First it signs in to Google Cloud without any stored key:

1. GitHub issues the run a short-lived OIDC token that says "repository X, branch `main`".
2. Workload Identity Federation checks that token against the one repository and branch it trusts (§6.1).
3. Google returns a one-hour access token for the `gha-deployer` service account.
4. That access token signs Docker in to Artifact Registry.

Then it builds the image and pushes it:

- The image is tagged with the commit SHA, which is handy for people. What the job passes on to `deploy`, though, is the **digest**. A tag can be moved to another build; a digest cannot, so what was built is exactly what is deployed.
- `cache-from` / `cache-to: type=gha` keeps Docker's build layers in GitHub's cache. A typical code-only change rebuilds a single layer.
- The registry is Artifact Registry rather than GitHub's own (GHCR) because Cloud Run pulls from Artifact Registry directly. Other registries would need a proxy in between.

### 3.3 `deploy` — start without traffic, test, then switch

```text
deploy-cloudrun (no_traffic: true, tag: candidate)
        │   new revision exists, 0 % traffic,
        │   reachable at https://candidate---<service>-<hash>.run.app
        ▼
scripts/smoke-test.sh <candidate URL>      GET /health → 200, GET / → 2xx/3xx (with retries)
        │ pass                    │ fail
        ▼                         ▼
update-traffic REVISION=100       job fails, production untouched
```

1. The new revision is created with **no traffic**. The `candidate` tag gives it its own address, separate from the one users visit.
2. The smoke test calls that address: the health page `/health` must answer 200, and the home page must answer normally. It retries for a while, because a new revision can take a few seconds to start.
3. If the test passes, 100 % of traffic moves to **that exact revision**, by name. If the test fails, the job stops and users never see the new version.

Why it is built this way:

- **Why not deploy first, then roll back if something breaks?** Because between the deployment and the moment someone notices, real users are served the broken version. Here a broken version never receives public traffic.
- **Why name the revision instead of saying "the latest"?** If anything else created a revision in the meantime, it is not promoted by accident.
- **The GitHub `production` environment** records every deployment (visible under *Deployments*). It is also where you can later add required reviewers or a waiting time, without editing the workflow.
- **A job summary** shows the image digest and revision on the run's page, even when the job fails.

---

## 4. Security model

| Risk | What this pipeline does about it |
|---|---|
| Stolen cloud credentials | There are none to steal. OIDC tokens live for minutes, and Google accepts only tokens from this repository's `main` branch (§6.1). |
| GitHub's own token can do too much | `permissions: {}` at the top removes every permission; each job asks only for what it needs (`contents: read`, and `id-token: write` only to sign in to Google). |
| A third-party action is replaced by a malicious release | Every action is pinned to a commit SHA, with the human-readable version in a comment. Dependabot proposes updates to both. |
| A dependency runs malicious code when installed | `npm ci --ignore-scripts`, in CI and in the `Dockerfile`. |
| A pull request from a fork tries to steal secrets | Fork pull requests reach only `verify`, which has no secrets and cannot sign in to Google. |
| Script injection: text from a pull request (a title, a branch name) ends up executed as a command | Values reach shell scripts through environment variables (`env:`), never pasted into the script with `${{ }}`. |
| The running application is compromised | The image is "distroless": it contains the application and its runtime but no shell or package manager for an attacker to use, and it runs as a non-root user. Cloud Run runs it as `web-runtime`, which has only the permissions the application needs. |

This is a delivery pipeline, not a security pipeline. It does not scan code or dependencies for vulnerabilities. [DevSecOps — Startup](../../devsecops/startup/README.md) adds those scans for the same team size, at no cost.

---

## 5. Repository contract

The workflow expects your repository to provide:

| Item | Expectation |
|---|---|
| `.nvmrc` | The Node.js major version: `26`, the version of both images in the `Dockerfile` |
| `package.json` scripts | `lint`, `typecheck`, `test` and `build` (`build` writes `dist/server.js`) |
| `package-lock.json` | Committed. `npm ci` refuses to run without it |
| An HTTP service | Listens on the port given in `$PORT`. `GET /health` returns 200 without signing in. Not `/healthz`: Cloud Run reserves some paths that end in `z`, and its front end answers 404 to them before your container sees the request ([Cloud Run known issues](https://cloud.google.com/run/docs/known-issues#ah)) |
| `Dockerfile` | The one in this folder works as is with the layout above |

---

## 6. One-time setup

### 6.1 Google Cloud

These commands create the image registry, the two service accounts, the permissions the deployer needs, and the trust between GitHub and Google:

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

The `--attribute-condition` line is the one that matters most. Google rejects a token from any other repository, or from any branch other than `main`, before any service account is even considered.

The same setup is also available as Terraform code in [DevOps · Startup infrastructure](../../../infrastructure/devops/startup/README.md).

### 6.2 GitHub repository variables

In GitHub: *Settings → Secrets and variables → Actions → Variables*. These are identifiers, not secrets, so they are variables: their values stay visible in logs and to reviewers.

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

Deploying with no traffic needs a service that already exists. Create it once, by hand or with infrastructure code, for example `gcloud run deploy web --image=us-docker.pkg.dev/cloudrun/container/hello --region=$REGION --allow-unauthenticated`. Every deployment after that goes through the pipeline.

### 6.4 Branch protection

Add a ruleset on `main` that requires a pull request, requires the **`verify`** check to pass, and blocks force pushes. Without it, someone could push to `main` directly and skip the checks.

---

## 7. Operating it

| Situation | What happens, and what to do |
|---|---|
| The smoke test fails | The job fails, and production keeps serving the previous revision. The failed revision stays at 0 % traffic so you can read its logs in Cloud Run. Fix the problem in a new pull request. |
| A bad release is discovered later | Send traffic back to the previous revision: `gcloud run services update-traffic web --region=$REGION --to-revisions=<previous-revision>=100`. It takes seconds and needs no rebuild. |
| Redeploy without changing code | *Actions → ci-cd → Run workflow* on `main`. |
| Old revisions pile up | Revisions with no traffic cost nothing. Delete old ones from time to time. |
| The smoke test must sign in | If the service requires Google sign-in, have the workflow request an identity token (`google-github-actions/auth` with `token_format: id_token`) and pass it to the test as `SMOKE_BEARER_TOKEN`. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| One workflow file | Separate files for checks and deployment | One place to read. Splitting pays off at Scale-up, where several deployments share the same steps. |
| Start without traffic, test, then switch | Deploy, then roll back on failure | A broken version never serves users. |
| Cloud Run | Kubernetes (Google's GKE or Amazon's EKS) | No cluster to patch or upgrade, and per-version traffic control is built in. |
| Deploy by digest | Deploy by a tag such as `:latest` | A digest cannot change: what was tested is what serves. |
| Variables for identifiers | Everything stored as secrets | Identifiers are not sensitive. Hiding them as secrets would also hide them from logs and reviewers. |
| No staging environment | A staging copy of production | Testing the new version in production, before it gets traffic, is closer to reality and costs nothing while idle. |

---

## 9. When to move to the next tier

Move to [Scale-up](../scaleup/README.md) when one of these becomes true:

- Two or more teams deploy, and production needs a **staging** step and a **required approval**.
- Tests need **real services**, such as PostgreSQL or Redis, rather than mocks.
- You run on **Kubernetes**, and its configuration files must be validated before they reach a cluster.
- Several repositories would copy this deployment logic. That is when **reusable workflows** (one deployment definition, called from many places) pay for themselves.

---

## 10. Validation and known limitations

**Checked without running it** (statically):

- `actionlint` 1.7.12, a checker for GitHub Actions workflows, with `shellcheck` 0.11.0 on every shell script inside it;
- `zizmor` 1.33.1, a security auditor for workflows, run offline;
- this site's build, which checks that every action is pinned to a full commit SHA;
- `scripts/smoke-test.sh`, run against a small local test server, for both a passing and a failing service.

**Run end to end** on 2026-12-21, on a new Google Cloud project, by following the [tutorial](../../../infrastructure/devops/startup/TUTORIAL.md): [cyberpunk042/devops-startup-demo](https://github.com/cyberpunk042/devops-startup-demo) holds the runs and their logs. Tests, build, push by digest, a deploy with no traffic, the smoke test on the candidate's own URL, and the traffic shift all passed. The first attempt stopped at the smoke test, because Cloud Run reserves some paths that end in z; production kept the previous revision, as designed. The health path is now `/health`, not `/healthz`.

**Limitations:**

- The first deployment of a new service is manual (§6.3).
- The smoke test proves that the new version starts and answers. It does not test what the application does.
- One zizmor check, `self-repository`, is turned off in this catalogue's lint settings. It conflicts with actionlint on a newer GitHub syntax for referencing files in the same repository, and actionlint's checks were judged more valuable. This single-file pipeline does not use that syntax.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ci-cd.yml`](./.github/workflows/ci-cd.yml) | The pipeline |
| [`scripts/smoke-test.sh`](./scripts/smoke-test.sh) | Calls the health page and the home page, with retries |
| [`Dockerfile`](./Dockerfile) | Builds the image in two stages, from base images pinned by digest, into a distroless image that runs as a non-root user |
| [`.dockerignore`](./.dockerignore) | Keeps `.git`, `.env*` files and build output out of the image |
| [`.github/dependabot.yml`](./.github/dependabot.yml) | Weekly grouped updates for npm packages, actions and base images, each waiting 7 days after release |
