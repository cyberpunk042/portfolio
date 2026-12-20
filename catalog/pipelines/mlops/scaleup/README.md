# MLOps — Scale-up: versioned data, a model registry and champion / challenger releases

**What this is.** The pipeline for a small machine-learning team with several models and data that is refreshed regularly. Training data is versioned outside Git, and every model is recorded in a registry with what it was built from. A new model replaces the one in production only if it scores better on the same data, has run in staging, and a person has approved it. It keeps the [Startup](../startup/README.md) churn example, so you can compare the two directly.

**The problem it solves.** Once data outgrows Git and models are retrained every week, three questions become hard to answer:

- Which data and code produced the model now in production?
- Is the new model really better, or was it just tested on easier rows?
- Who decided to ship it?

The Startup tier answers none of them: the data lives in Git, production's scores are a file someone commits by hand, and `main` goes straight to production.

**How it works**, in five steps:

1. **Reproduce and compare, on every pull request.** The data is fetched from cloud storage with DVC, and the training steps run in a fixed order in which training cannot start unless the data check passed. The current production model (the *champion*) is downloaded and scored on the same held-out rows as the new one (the *challenger*). The gate compares the two.
2. **Train and register, on `main` and every Monday.** The same steps run with the trainer's permissions; the weekly run first pulls the newest data export. A model that passes is registered in MLflow as a new version, with its parameters, scores, Git commit and data fingerprint, and labelled `@challenger`.
3. **Build from the registry.** The container image is built from that registered version, so what ships is what was recorded.
4. **Staging, approval, production.** The image is started on Cloud Run in staging without traffic, tested, and given the traffic. Production waits for a reviewer, who can see the staging address, the model card and the comparison; then the same image goes through the same steps there.
5. **Hand over the title.** The new version becomes `@champion`, the old one `@previous`, so the next comparison and any rollback use them automatically.

**What you need:** a Google Cloud project with a storage bucket for DVC, an MLflow server on Cloud Run, two Cloud Run services (staging and production), and the setup in §6; its [infrastructure stack](../../../infrastructure/mlops/scaleup/README.md) creates them. **What you get:** every production model traceable to its exact data, code and parameters; a fair comparison with production on the same rows; and a person's approval before any model reaches customers.

> **Size:** 15–150 engineers, a small ML team (2–8 people), several models, data refreshed by a data platform.
> **Goal:** every production model can be traced back to its exact data, code and parameters. A new model replaces the current one only if it beats it **on the same rows**, and only after it has run in staging and a person has approved it.
> **Platform:** GitHub Actions (hosted runners), DVC on Google Cloud Storage, an MLflow tracking server and model registry on Cloud Run, serving on Cloud Run.

This tier keeps the [Startup](../startup/README.md) churn project: the data contract, the model code, the serving API and the gate script. It changes **where things live** and **who decides what is in production**:

| Concern | Startup | Scale-up |
|---|---|---|
| Training data | `data/train.csv` committed to Git | DVC pointer in Git, data in GCS, refreshed from the data platform's export |
| Pipeline | Steps in a workflow | A DVC DAG (`dvc.yaml`) that runs the same way on a laptop and in CI |
| "Production model" | `metrics/baseline.json` committed by hand | MLflow registry alias `@champion` |
| Comparison with production | Production's metrics from its own test set | Champion and challenger scored **on the same held-out rows** |
| Model file format | joblib (pickle) | skops: loads only an allow-listed set of types |
| Retraining | A PR | A PR, **or** weekly on the newest data |
| Release path | main → production | main → registry → staging → **approval** → production → `@champion` |


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what runs, on which event | §2 |
| Understand each job: data, comparison, registry, release | §3 |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/mlops/scaleup/TUTORIAL.md) |
| Retrain, roll back or handle a blocked model | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. |
| Pull request (PR; plural PRs) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed. |
| DVC (Data Version Control), remote, pointer | DVC versions large data outside Git. The data sits in a *remote* (here a storage bucket); Git keeps only a small *pointer* file (`data/train.csv.dvc`) with its fingerprint. |
| DAG (directed acyclic graph), `dvc repro` | The steps in [`dvc.yaml`](./dvc.yaml) and what each depends on. `dvc repro` runs them in that order and re-runs only the steps whose inputs changed. |
| MLflow, tracking server, model registry | MLflow records each training run (parameters, scores, files) on a tracking server, and keeps numbered model versions in a registry. |
| Alias: `@champion`, `@challenger`, `@previous` | Movable labels on registry versions: the model in production, the newest candidate, and the one before production (for rollback). |
| Held-out rows | Rows kept aside during training and used only to measure. Both models are scored on the same ones. |
| ROC (receiver operating characteristic) AUC (area under the curve), precision (P), recall (R) | The scores the gate uses; see the [Startup](../startup/README.md) glossary for what each means. |
| Gate results: PASS (registered), BLOCKED (not registered) | What the metric gate prints for a challenger. |
| skops | A safe model file format: it loads only an allow-listed set of Python types, unlike pickle, which can run any code. |
| Lineage | The record of what a model was built from: Git commit, data fingerprint, parameters, logged with the model (§3.3). |
| GCS (Google Cloud Storage) | Google's object storage; the DVC remote is a bucket in it. |
| Service account: reader, trainer | Google identities the jobs act as. Pull requests use the reader, which cannot write to the data remote; `main` uses the trainer. |
| WIF (Workload Identity Federation), OIDC (OpenID Connect) | GitHub proves which repository and branch a run comes from with a short-lived OIDC token; Google exchanges it for temporary access, so no key or password exists. |
| ID token, audience | A signed token naming the service it is for (its audience), here the MLflow server's address. Cloud Run checks it before letting a request through. |
| HEAD, workspace | Columns of `dvc params diff`: the committed value (HEAD, the current commit) and the value in the working copy. |
| Candidate | A new Cloud Run revision started with no traffic and a `candidate` tag, so it can be tested on its own address first. |
| GitHub environment | A named target (`staging`, `production`) with its own variables and, for production, required reviewers. |
| GHCR (GitHub Container Registry), GPUs (graphics processing units) | GHCR is GitHub's image registry, where the uv image comes from. GPUs are the accelerators that the next tier trains on. |
| UTC (Coordinated Universal Time) | The time zone of the weekly schedule. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| An ML team with models that matter to revenue | Data lives in a warehouse or lake and changes weekly | Models need GPUs, fairness evidence or a formal model-risk sign-off (→ [Enterprise](../enterprise/README.md)) |
| A team that has lost track of "which data trained this model?" | You need lineage, not folklore | Regulators or auditors ask for signed, attestable artefacts |
| A product team that wants a model in staging before production | You already have staging for services | Several clusters and a GitOps platform serve models |

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  subgraph PR["pull_request (ml-ci.yml)"]
    Q[quality<br/>ruff · pytest · registry tests] 
    R[reproduce<br/>dvc pull · dvc repro<br/>champion vs challenger · gate]
  end
  subgraph MAIN["push to main · weekly · manual (ml-train.yml)"]
    C[ci] --> T[train<br/>dvc update? · repro · gate<br/>register @challenger]
    T --> B[build<br/>image from registry version]
    B --> S[staging<br/>candidate → smoke → 100 %]
    S --> P[production<br/>approval → candidate → smoke → 100 %]
    P --> M[promote<br/>@champion · @previous]
  end
```

| Event | quality | reproduce + gate | register | staging | production | promote |
|---|---|---|---|---|---|---|
| `pull_request` (same repository) | ✅ | ✅ | — | — | — | — |
| `pull_request` (fork) | ✅ | — (no cloud credentials) | — | — | — | — |
| `push` to `main` (model paths) | ✅ | ✅ on committed data | ✅ | ✅ | ✅ after approval | ✅ |
| `schedule` (Mondays 04:23 UTC) | ✅ | ✅ on **refreshed** data | ✅ | ✅ | ✅ after approval | ✅ |
| `workflow_dispatch` | ✅ | ✅ (refresh is an input, default on) | ✅ | ✅ | ✅ after approval | ✅ |

---

## 3. Job-by-job walkthrough

### 3.1 `quality` (`ml-ci.yml`)

As in Startup: `uv sync --locked`, `ruff check`, `ruff format --check`, `pytest`. There are **17 tests**, including the prediction log, which works as in Startup. Two test files are new:

| Test | What it proves |
|---|---|
| [`tests/test_model_io.py`](./tests/test_model_io.py) | A model saved with skops loads with identical predictions. A file containing any type outside the allow-list is **refused**. |
| [`tests/test_registry.py`](./tests/test_registry.py) | Starts a **real MLflow tracking server** (SQL backend store, proxied artifact storage, on a random local port). It then runs the full lifecycle over HTTP, exactly as CI does: no champion → register → promote (idempotent) → champion scored on the same rows equals the challenger → register v2 → promote → `@previous` = v1 → download → rollback → second rollback refused. A non-numeric version is rejected. |

The full `mlflow` package (server included) is in the `dev` group only to run that test server. Credentialed jobs install `--no-dev --group pipeline`: `dvc[gs]` and `mlflow-skinny`, the client only.

### 3.2 `reproduce` (`ml-ci.yml`, pull requests)

1. **Guard.** It runs only for PRs whose branch is in this repository. Fork PRs never receive a cloud token. Dependabot PRs *do* run it: GitHub withholds Actions secrets from Dependabot runs, but this job uses OIDC, not secrets. That matters, because a scikit-learn upgrade is exactly the kind of change that can move a model's metrics.
2. **One auth step, two credentials.** `google-github-actions/auth` with `token_format: id_token` does two things:
   - It writes a Workload Identity Federation credentials file, which DVC's GCS remote uses.
   - It returns an **ID token whose audience is the MLflow server URL**. MLflow sends `MLFLOW_TRACKING_TOKEN` as `Authorization: Bearer …`, and Cloud Run's IAM check validates it.

   No password or API key exists anywhere. The PR job uses a **reader** service account.
3. `dvc remote add --local` from the `DVC_REMOTE_URL` variable, then `dvc pull data/train.csv.dvc`.
4. **`dvc repro`** runs the DAG in [`dvc.yaml`](./dvc.yaml):

   ```
   data/train.csv.dvc → validate → train → evaluate
   ```

   - `validate` writes `artifacts/data_report.json` **only if the data contract holds**.
   - `train` depends on that file, so DVC cannot train on data that failed. A plain "run validation first" step could be skipped or reordered; this dependency cannot.
   - Outputs are `cache: false`, because the registry, not DVC, stores models. `dvc.lock` still records every input and output hash.
5. **`dvc params diff <base sha> --md`** puts a table of parameter changes in the job summary. Verified output for a threshold change:

   | Path | Param | HEAD | workspace |
   |---|---|---|---|
   | params.yaml | decision_threshold | 0.35 | 0.4 |

6. **Champion vs challenger** ([`scripts/registry.py champion-metrics`](./scripts/registry.py)):
   - It downloads the model behind `@champion` and loads it through the skops allow-list.
   - It scores that model on **this run's** held-out rows, at **this run's** decision threshold.
   - Comparing each model's own historical metrics would compare two different test sets. This compares the two models.
7. **Gate:** the same [`check_metrics.py`](./scripts/check_metrics.py) as Startup, with floors and maximum regression from [`metrics/thresholds.json`](./metrics/thresholds.json). The "Production" column is now the champion on the same rows.

### 3.3 `train` (`ml-train.yml`)

The same steps as `reproduce`, with three differences:

| Difference | Detail |
|---|---|
| **Fresh data** on `schedule` (and on `workflow_dispatch` unless unchecked) | `dvc update data/train.csv.dvc` re-imports the newest export from the URL recorded by `dvc import-url`, then `dvc push` stores that exact version in the DVC remote. |
| Trainer identity | A **trainer** service account. It can write to the DVC remote and to MLflow; the PR reader cannot write to the remote. |
| **Register** | `registry.py register` logs one MLflow run and registers it as a new version with alias **`@challenger`**. |

The MLflow run contains:

| Logged | Content |
|---|---|
| Params | Flattened `params.yaml` |
| Metrics | Held-out metrics |
| Tags | `git_sha`, `data_md5` (from the DVC pointer), `ci_run` (link to the workflow run) |
| `lineage/` artefacts | `train.csv.dvc`, `dvc.lock`, `params.yaml`, `MODEL_CARD.md` |
| Model | skops format, signature, input example |

The version itself also gets the `git_sha`, `data_md5` and `run_id` tags.

**Lineage, precisely.** After a scheduled refresh the new DVC pointer is **not committed** to Git. The bot would need write access to `main`, and the history would fill with data bumps. Instead:
- the pointer is pushed to the DVC remote;
- it is logged with the model.

To reproduce any registered version: check out its `git_sha`, copy `lineage/train.csv.dvc` from its run over `data/train.csv.dvc`, then run `dvc pull && dvc repro`.

**Measured locally:** DVC `import-url`, `update`, `push` and `pull` against a local "bucket" and remote, plus a real MLflow server. The champion was version 1, trained on 5,000 rows (ROC AUC 0.838).

| Run | Challenger ROC AUC / P / R | Champion on the same rows | Gate |
|---|---|---|---|
| Scheduled refresh, a new month of normal data (6,000 rows) | 0.846 / 0.559 / 0.648 | 0.840 / 0.512 / 0.587 | **PASS**: registered |
| Broken upstream export (labels shuffled, schema still valid) | 0.529 / 0.277 / 0.174 | 0.484 / 0.194 / 0.215 | **BLOCKED**: all three floors, and recall regression |

The second row is the case the data contract **cannot** catch: every column has the right type and range, but the labels are wrong. Two things stopped it:
- **the floors**: no model trained on noise reaches ROC AUC 0.75;
- **scoring the champion on the new rows**: the champion's score collapsed too (0.484), which tells the on-call person the data is broken, not the challenger.

### 3.4 `build`

1. Downloads the model **from the registry by version number** (`registry.py download`). The file must load through the skops allow-list before anything is built from it.
2. Builds the [`Dockerfile`](./Dockerfile). It is the same multi-stage, digest-pinned, non-root image as Startup, with `model.skops` copied in.
   - The tag is `model-v<version>`.
   - The image carries labels `ml.model.name` and `ml.model.version`.
3. Outputs the image reference **pinned by digest**.

This job uses no dependency cache (the same for `train` and `promote`). A release job must not restore anything a PR run could have written; `zizmor`'s `cache-poisoning` audit enforces this.

**Verified locally** (see §10):
- The image was built and run with a read-only root filesystem as uid 10001.
- The smoke test passed.
- `mlflow` is **not** in the runtime image: serving needs only skops.

### 3.5 `staging` and `production` ([`_deploy.yml`](./.github/workflows/_deploy.yml))

One reusable workflow, called twice with the **same digest**:

1. Refuses any image reference not pinned by `@sha256:`.
2. Deploys a Cloud Run revision with **no traffic**, tagged `candidate`.
3. Smoke test: health, a prediction in [0, 1], and 422 on invalid input.
4. Records the revision currently serving 100 %, shifts traffic to the new revision, and writes the exact rollback command into the job summary.

Service name, region and runtime identity are **GitHub environment variables**, so the file has no `if staging … else …`. The `production` environment has **required reviewers**, so the approval happens before any production step runs. Reviewers see the staging URL, the model card and the gate table from the same run.

### 3.6 `promote`

After production succeeds, `registry.py promote`:
- moves `@champion` to the new version;
- moves the old champion to `@previous`.

It is idempotent, so re-running the job is safe. The next PR and the next scheduled run compare against this version automatically, with no `baseline.json` to commit.

---

## 4. Security model

| Concern | Control |
|---|---|
| Cloud credentials | WIF/OIDC everywhere; **three** service accounts: reader (PRs: read DVC remote, call MLflow), trainer (write DVC remote, call MLflow), deploy (push images, deploy Cloud Run) |
| MLflow authentication | MLflow on Cloud Run with IAM (`roles/run.invoker`); CI presents a short-lived Google ID token (audience = server URL). No MLflow passwords. |
| Model deserialization | **skops**, never pickle, from the registry to serving. Allowed types are a list in [`src/churn/model_io.py`](./src/churn/model_io.py), so widening it is a reviewed code change; a tampered file with any other type is refused (tested). |
| Supply chain | `uv.lock` + `--locked`; credentialed jobs install **no dev tools**; actions pinned by SHA; Dependabot (uv, docker, actions) with cooldown |
| Cache poisoning | No caches in release jobs (`train`, `build`, `promote`) |
| Fork PRs | No OIDC token, no cloud access; `quality` only |
| Telemetry | `DVC_NO_ANALYTICS=1`, `core.analytics = false`, `MLFLOW_DISABLE_TELEMETRY=true`: CI does not phone home |
| Deploy | Digest-pinned image, approval on `production`, candidate revision smoke-tested before traffic |

**Known gap, stated plainly:** Cloud Run IAM is all-or-nothing. The PR job's ID token could *write* to MLflow, for example create runs. It cannot touch the DVC remote or deploy anything, and the guard limits it to same-repository branches. If that matters to you, put MLflow behind its own authorization (MLflow's built-in `basic-auth` app with per-model permissions, or a proxy), and give the reader identity read-only rights there.

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| `data/train.csv.dvc` | Created once with `dvc import-url gs://<data-platform-bucket>/exports/churn/train.csv data/train.csv` and committed. It is not in this folder because its hashes come from your data. |
| `dvc.lock` | Written by `dvc repro`; commit it from your first local run. CI logs its own copy to each MLflow run. |
| `.dvc/config` | Committed with analytics off; the remote URL stays local (`DVC_REMOTE_URL`) |
| `params.yaml`, `data/schema.json`, `metrics/thresholds.json` | Reviewed like code; `params.yaml` keys are DVC parameters |
| `src/churn/model_io.py` | `TRUSTED_TYPES` changes need a security-minded reviewer (CODEOWNERS) |

### 5.1 Repository variables

| Variable | Example | Used by |
|---|---|---|
| `GCP_WIF_PROVIDER` | `projects/123/locations/global/workloadIdentityPools/github/providers/github` | all jobs |
| `GCP_ML_READER_SA` | `ml-reader@ml-prod.iam.gserviceaccount.com` | `reproduce`, `build` |
| `GCP_ML_TRAINER_SA` | `ml-trainer@ml-prod.iam.gserviceaccount.com` | `train`, `promote` |
| `GCP_DEPLOY_SA` | `deployer@ml-prod.iam.gserviceaccount.com` | `build`, `_deploy` |
| `MLFLOW_TRACKING_URI` | `https://mlflow-abc123-ew.a.run.app` | all ML jobs (also the ID-token audience) |
| `DVC_REMOTE_URL` | `gs://ml-prod-dvc/churn` | `reproduce`, `train` |
| `GCP_PROJECT_ID`, `GCP_REGION`, `GAR_REPOSITORY` | `ml-prod`, `europe-west1`, `models` | `build` |

### 5.2 Environment variables (`staging` and `production`)

`CLOUD_RUN_SERVICE` (e.g. `churn-staging` / `churn`) and `CLOUD_RUN_RUNTIME_SA`. `GCP_REGION` and `GCP_DEPLOY_SA` can also be overridden per environment, for example a separate production project.

---

## 6. One-time setup

Steps 1 to 4 and 6 are Terraform in [MLOps · Scale-up infrastructure](../../../infrastructure/mlops/scaleup/README.md), which sets the variables of §5.1 and §5.2 under these names (a unit test fails if they drift). What it builds, for reference:

1. **MLflow server** on Cloud Run, authenticated (no `allUsers` invoker), with its backend in Cloud SQL and its artifacts in a bucket. It is equivalent to:

   ```bash
   mlflow server --host 0.0.0.0 --port 8080 \
     --backend-store-uri "postgresql://…/mlflow" \
     --artifacts-destination gs://ml-prod-mlflow-artifacts \
     --allowed-hosts "mlflow-abc123-ew.a.run.app"
   ```

   - `--artifacts-destination` with the default `--serve-artifacts` means clients upload and download **through the server**, so CI never needs bucket credentials for models.
   - `--allowed-hosts` is MLflow 3's Host-header check.
   - `roles/run.invoker` on the service goes to the reader and trainer service accounts only.
2. **DVC remote** bucket: `roles/storage.objectViewer` for the reader. The trainer gets `objectViewer` and `objectCreator`, so it can add data versions but never delete or overwrite one. Both also need read access on the data platform's export bucket, which `dvc update` reads; that bucket is not the stack's, and its `data_platform_grants` output lists what to ask for.
3. **Workload Identity provider** restricted to this repository by ID. The trainer and builder service accounts are bound only to `ref:refs/heads/main`, so PR branches can never impersonate them. Each deployer is bound only to its environment.
4. **Environments:** `staging` with no reviewers; `production` with required reviewers and "prevent self-review"; both restricted to `main`.
5. **First data import** (by hand): `dvc import-url …`, `dvc push`, `dvc repro`, then commit `data/train.csv.dvc` and `dvc.lock`.
6. **Ruleset on `main`:** require `Lint & tests` and `Reproduce & compare with champion`.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Scheduled run **BLOCKED** | Compare the champion's column with the challenger's. If the champion *also* collapsed on the new rows, the **data** is broken: talk to the data platform. Production is untouched. If only the challenger is worse, investigate drift or features. |
| Rollback serving | Run the exact command printed in the production job summary (`update-traffic … --to-revisions=<previous>=100`) |
| Rollback the registry | `python scripts/registry.py rollback`: `@champion` → `@previous`. Do this too, so the next gate compares against the model that is actually serving. |
| Reproduce a registered model | Check out the version's `git_sha` tag, restore `lineage/train.csv.dvc` from its run, then `dvc pull && dvc repro` |
| Run the pipeline locally | `uv sync --group pipeline`, `dvc remote add --local -d storage gs://…`, `dvc pull`, `dvc repro` |
| Change the threshold | Edit `params.yaml` in a PR: `dvc params diff` and the gate table show the effect before merge |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| Score the champion on the challenger's rows | Compare stored metrics | Different test sets make the comparison meaningless when data changes, which is exactly when retraining happens. |
| Registry aliases (`@champion`, `@challenger`, `@previous`) | Model stages (deprecated in MLflow) | Aliases are MLflow's current mechanism, are mutable pointers and are scriptable. |
| Build the image from the **registry**, not the workspace | Reuse the training job's files | What ships is what the registry says, by version number; the registry becomes the single source of truth. |
| skops | pickle / joblib / cloudpickle | Loading a pickle executes code. A registry shared by a team turns every model file into untrusted input. |
| `dvc import-url` + `dvc update` | Copying exports into Git, or a cron job outside CI | The pointer records exactly which export was used; refreshing is one command; old versions stay in the remote. |
| DVC outputs not cached | Cache models in DVC as well | Two model stores drift apart. DVC handles data, MLflow handles models. |
| Gate failure = red run | Silently skip release | A blocked scheduled run is a signal someone must read; a quiet skip hides broken data for weeks. |
| MLflow behind Cloud Run IAM | MLflow basic-auth with a password secret | No long-lived secret; tokens expire within an hour. See §4 for the authorization gap. |

---

## 9. When to move to the next tier

- Training needs **GPUs** or more than hosted runners offer → self-hosted GPU runners.
- You must show a model treats groups fairly → a **fairness gate**.
- Auditors ask "prove this file is the model you evaluated" → **signed models** and **provenance attestations**.
- Releases need a documented **model risk** sign-off → a governance approval environment.
- Models are served on Kubernetes by a platform team → **GitOps** with canary rollouts (KServe).
- You need to retrain **because the data drifted**, not because it is Monday → **drift monitoring**.

---

## 10. Validation and known limitations

**Validated:**

- `actionlint` (including the reusable-workflow contracts of `ml-ci.yml` and `_deploy.yml`), `shellcheck`, and `zizmor` with no findings after the cache-poisoning fix described in §3.4.
- `uv lock` / `uv sync --locked` (uv 0.13.16; DVC 3.67.1, mlflow-skinny 3.18.1, skops 0.16.0, scikit-learn 1.10.0), `ruff` clean, **17/17 pytest** tests, including the registry lifecycle against a real MLflow 3.18.1 server.
- DVC end to end with local storage standing in for GCS:
  - `import-url`, `push`, `repro` (validate → train → evaluate, `dvc.lock` written), `params diff`;
  - `update` on a changed source;
  - `pull` in a fresh clone **after the source was deleted**, which proves the remote holds the frozen version.
- The registry with the **skinny client only** (`--no-dev --group pipeline`, no Flask or SQLAlchemy installed): register → promote → rollback → download.
- The serving image: built, run read-only as uid 10001, smoke test passed, no MLflow inside. The uv stage was substituted locally with the same uv version from PyPI, because this environment cannot reach GHCR's blob storage.

**Not executed end to end:** GitHub-hosted runs, GCS, Cloud Run IAM in front of MLflow, the deployments.

**Limitations:**

- The synthetic data and its "broken export" are stand-ins; thresholds must come from your business case.
- `dvc params diff` shows parameter changes only. Data changes in a PR appear as a changed `data/train.csv.dvc` hash in the diff, and in the gate.
- One model per repository. With several models, keep this layout per model directory and add `paths` filters per model.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ml-ci.yml`](./.github/workflows/ml-ci.yml) | PR checks: quality, reproduce, champion vs challenger gate |
| [`.github/workflows/ml-train.yml`](./.github/workflows/ml-train.yml) | Train → register → build → staging → production → promote |
| [`.github/workflows/_deploy.yml`](./.github/workflows/_deploy.yml) | Reusable Cloud Run deploy (candidate → smoke → traffic) |
| [`dvc.yaml`](./dvc.yaml), [`.dvc/config`](./.dvc/config), [`.dvcignore`](./.dvcignore) | The DVC pipeline and settings |
| [`scripts/registry.py`](./scripts/registry.py) | MLflow registry: champion metrics, register, download, promote, rollback |
| [`src/churn/model_io.py`](./src/churn/model_io.py) | skops save/load with the trusted-type allow-list |
| [`src/churn/`](./src/churn/train.py) | Contract (with report for DVC), train, evaluate, serve |
| [`scripts/check_metrics.py`](./scripts/check_metrics.py), [`scripts/model_card.py`](./scripts/model_card.py), [`scripts/smoke_test.sh`](./scripts/smoke_test.sh), [`scripts/make_synthetic_data.py`](./scripts/make_synthetic_data.py) | Gate, model card, smoke test, demo data (unchanged from Startup) |
| [`tests/`](./tests/test_registry.py) | Contract, gate, API, skops allow-list, registry lifecycle |
| [`params.yaml`](./params.yaml), [`data/schema.json`](./data/schema.json), [`metrics/thresholds.json`](./metrics/thresholds.json) | Parameters, data contract, release criteria |
| [`pyproject.toml`](./pyproject.toml), [`uv.lock`](./uv.lock) | Locked environment with `pipeline` and `dev` groups |
| [`Dockerfile`](./Dockerfile), [`.dockerignore`](./.dockerignore) | Serving image with the registered model inside |
| [`.github/dependabot.yml`](./.github/dependabot.yml) | uv, Docker and Actions updates |
