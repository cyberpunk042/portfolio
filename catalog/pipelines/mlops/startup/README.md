# MLOps — Startup: train, gate and serve a model from one workflow

**What this is.** One GitHub Actions workflow that trains a machine-learning model, checks it, and puts it into production on Google Cloud Run, for a small team with one model. The example model predicts which customers are likely to cancel (churn); the model is deliberately simple, because the point is the pipeline around it.

**The problem it solves.** With a model, the code can be perfectly correct while the result is worse: the data changed, a setting changed, or the new model is simply less accurate than the one in production. Ordinary tests do not catch that. Small teams also tend to retrain by hand, "when someone remembers", with no record of what was trained on what, and the file that reaches production is not always the one that was measured.

**How it works**, in four steps:

1. **Check the code.** Lint and unit tests run in a locked Python environment, so everyone uses exactly the same library versions.
2. **Check the data.** The training data is compared with a written contract: required columns, types, value ranges, duplicates, missing values and the share of customers who churned. If any rule is broken, training does not run.
3. **Train and judge the model.** The model is trained, then measured on data it never saw. A gate blocks it if its scores fall below fixed minimums or drop compared with the model in production. A model card (a short description of the model, its data, its scores and its limits) is written. On a pull request, this shows the new model's scores next to production's before anyone merges.
4. **Ship the model that was judged.** On `main` only, the exact model file from step 3 is built into a container image, started on Cloud Run without traffic, tested on its own address, and then given all the traffic. Nothing is retrained in between.

**What you need:** a Google Cloud project (its [infrastructure stack](../../../infrastructure/mlops/startup/README.md) creates everything), a dataset small enough to keep in Git, and the setup in §6. No machine-learning platform to run. **What you get:** a model reaches production only when its code, its data and its quality all pass, every retraining is a reviewed pull request, and one image fingerprint identifies the code, the libraries and the model together.

> **Size:** 1–15 engineers, one or two people doing ML alongside product work, one model in production.
> **Goal:** a model reaches production only if its **data**, **code** *and* **quality** pass, and the serving image is exactly the model that was evaluated.
> **Platform:** GitHub Actions (hosted runners) → Artifact Registry → Cloud Run. No ML platform to operate.

The example is a churn classifier: tabular data, scikit-learn, FastAPI. The pipeline is the point; the model is deliberately simple.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what runs, and when | §2 |
| Understand each gate and what makes it fail | §3 |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/mlops/startup/TUTORIAL.md) |
| Retrain, change a threshold or handle a blocked model | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. |
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. Here, retraining is one too: change the data or `params.yaml` and open a pull request. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed. |
| Model, training | A model is the file (`model.joblib`) that turns a customer's data into a probability of churn. Training is the program that produces it from historical data. |
| Data contract | The written rules the training data must meet, in [`data/schema.json`](./data/schema.json), enforced by [`src/churn/data.py`](./src/churn/data.py). |
| Holdout | Rows kept aside during training and used only to measure the model, so its scores reflect data it has never seen. |
| ROC (receiver operating characteristic) AUC (area under the curve) | One number from 0.5 (guessing) to 1.0 (perfect) for how well the model ranks customers who churn above those who stay. |
| Precision, recall | Of the customers the model flags, the share who really churn (precision); of the customers who really churn, the share the model flags (recall). |
| Decision threshold | The probability above which a customer is flagged. A business choice, stored in `params.yaml` (§3.3). |
| Metric gate, baseline | The check in [`scripts/check_metrics.py`](./scripts/check_metrics.py). The baseline, `metrics/baseline.json`, holds the scores of the model in production. |
| Gate results: PASS (may ship), BLOCKED (may not) | What the metric gate prints for a candidate model. |
| Model card | A short document written with every model: what it is for, its data, its scores, its parameters and its limits. |
| Candidate | The new version, started on Cloud Run with no traffic and a `candidate` tag, so it can be tested on its own address first. |
| Container image, digest | The application packaged to run anywhere, and its fingerprint (`sha256:…`). Here the model is inside the image, so one digest names code, libraries and model. |
| uv, `uv.lock` | uv installs Python and libraries; `uv.lock` records their exact versions, and `--locked` refuses to run if it is out of date. |
| Pickle, `joblib` | The Python file format the model is saved in. Loading a pickle can run code, so the service only loads the one built into its image (§4). |
| GCP (Google Cloud Platform), Cloud Run, Artifact Registry | Google's cloud; Cloud Run runs containers without managing servers; Artifact Registry stores the images. |
| Workload Identity Federation, OIDC (OpenID Connect) | GitHub proves which repository and branch a run comes from with a short-lived OIDC token; Google exchanges it for temporary access, so no key is stored. |
| GHCR (GitHub Container Registry) | GitHub's registry for container images, where the uv image comes from. |
| DVC (Data Version Control) | A tool that versions large datasets outside Git; it arrives at the next tier. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A small team with its first model in production | Training fits on a CI runner in minutes and the dataset fits in Git | Data outgrows Git, or you need to compare many experiments (→ [Scale-up](../scaleup/README.md)) |
| A team that retrains "when someone remembers" | You want retraining to be a reviewed PR like any other change | You need scheduled retraining or a staging environment for models |

**What makes ML CI different from software CI?** Code can be correct while the model is worse. This pipeline therefore has three independent gates:
1. **Code quality:** lint and tests.
2. **Data quality:** the data contract.
3. **Model quality:** the metric gate against floors *and* against the model in production.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  Q[quality<br/>ruff · pytest] --> T
  D[data<br/>contract] --> T[train<br/>evaluate · gate · card]
  T -->|main only| X[deploy<br/>image with model → candidate → smoke → traffic]
```

| Event | quality | data | train + gate | deploy |
|---|---|---|---|---|
| `pull_request` | ✅ | ✅ | ✅ (gate result + model card in the job summary) | — |
| `push` to `main` | ✅ | ✅ | ✅ | ✅ |

A pull request that changes `params.yaml`, the training code **or the data** shows the candidate model's metrics next to production's before anyone merges it.

---

## 3. Job-by-job walkthrough

### 3.1 `quality` — the locked environment

- `astral-sh/setup-uv` installs uv **0.13.16** and caches its package store, keyed on `uv.lock`.
- `uv sync --locked` fails if [`uv.lock`](./uv.lock) doesn't match [`pyproject.toml`](./pyproject.toml), so nobody gets silently different library versions. The Python interpreter comes from `requires-python` (3.13).
- `ruff check`, `ruff format --check` and `pytest` (13 tests covering the data contract, the metric gate and the API, including input validation and the prediction log).

### 3.2 `data` — the data contract

[`src/churn/data.py`](./src/churn/data.py) enforces [`data/schema.json`](./data/schema.json):

| Rule | Catches |
|---|---|
| Required columns | Upstream export renamed or dropped a column |
| Types, ranges, allowed categories | `tenure_months = -3`, a new `contract = "lifetime"` value |
| Uniqueness of `customer_id` | Duplicated export |
| Null fraction ≤ 2 % | A broken join |
| Minimum rows, label rate in [5 %, 60 %] | Truncated file, label pipeline bug |

Violations are printed as GitHub error annotations, one per problem, and the job fails. **Training never runs on data that breaks the contract.**

### 3.3 `train` — train, evaluate, gate, document

| Step | Output |
|---|---|
| `churn.train` | Stratified split (seed from `params.yaml`), `model.joblib`, `holdout.csv`, `training.json` |
| `churn.evaluate` | `metrics.json` on rows the model never saw, at the decision threshold from `params.yaml` |
| `scripts/check_metrics.py` | **The gate** (below) |
| `scripts/model_card.py` | `MODEL_CARD.md`: intended use, data, metrics, parameters, limitations; appended to the job summary |
| upload artifact `model` | The exact files the deploy job will ship |

**The metric gate** ([`metrics/thresholds.json`](./metrics/thresholds.json)) applies two rules:

| Rule | Example | Protects against |
|---|---|---|
| Absolute floors | ROC AUC ≥ 0.75, recall ≥ 0.55, precision ≥ 0.45 | Shipping a model that is useless for the business |
| Max regression vs production (`metrics/baseline.json`) | ROC AUC may not drop more than 0.01 | Silent decay: each model slightly worse than the last |

Measured locally on the synthetic dataset (5,000 rows):

| Model | ROC AUC | Precision | Recall | Gate |
|---|---|---|---|---|
| First version: weak-signal synthetic data, threshold 0.5 | 0.735 | 0.508 | 0.365 | **BLOCKED** (AUC and recall below floor) |
| Final: realistic signal strength in the generator, threshold 0.35 | 0.838 | 0.547 | 0.604 | **PASS** |
| Final metrics with ROC AUC lowered by 0.03 vs the baseline | — | — | — | **BLOCKED** (regression) |

The first row is a real outcome from building this example: the gate stopped a model that looked fine in code review. Two things changed to fix it, both measured before they were chosen:
- The data generator's signal strength was raised. At 2.0 the model reaches a typical churn-model AUC across two seeds.
- The decision threshold moved to 0.35.

The floors were **not** lowered.

**Why is the decision threshold a parameter?** For churn outreach, missing a customer who leaves costs more than an unnecessary call. The threshold is a business decision, so it lives in `params.yaml`, is reviewed like code, and the metrics are computed at that threshold.

### 3.4 `deploy` — the evaluated model, nothing else

1. Downloads the `model` artifact from the `train` job. **The deploy job never retrains**, so production serves the exact model that passed the gate.
2. Builds the [`Dockerfile`](./Dockerfile):
   - multi-stage, with uv and Python bases pinned by digest;
   - `uv sync --locked --no-dev` and a non-root runtime;
   - the model is copied *into* the image, so **one image digest identifies code, dependencies and model**.
3. Deploys to Cloud Run with **no traffic** on a `candidate` tag.
4. [`scripts/smoke_test.sh`](./scripts/smoke_test.sh) checks the candidate URL:
   - `/health` returns 200 (not `/healthz`: Cloud Run reserves some paths that end in `z`, see [its known issues](https://cloud.google.com/run/docs/known-issues#ah));
   - a real prediction is in [0, 1];
   - invalid input is rejected with 422.
5. Moves 100 % of traffic to that revision, then prints the new `metrics/baseline.json` for the team to commit.

Verified locally:
- The image was built with Docker. The uv stage was substituted with the same uv version from PyPI, because this environment cannot reach GHCR's blob storage.
- It runs as uid 10001 with a read-only root filesystem.
- The smoke test passed against it, and also against the service run with uvicorn.

---

## 4. Security model

| Concern | Control |
|---|---|
| Cloud credentials | Workload Identity Federation (OIDC), no keys; `id-token: write` only on `deploy` |
| Dependency drift | `uv.lock` + `--locked` everywhere; Dependabot `uv` ecosystem with a 7-day cooldown |
| Pickle deserialization | `joblib` (pickle) is only ever loaded from CI's own training artifact, baked into the image at build time; the API never accepts model files. [Enterprise](../enterprise/README.md) adds model signing. |
| Input abuse | Pydantic validation with ranges and enums; invalid input → 422 (smoke-tested) |
| Prediction log | One JSON line per prediction on stdout: features, probability, model version. The request has no customer identifier, so the log has none. Rejected requests are not logged. The [infrastructure](../../../infrastructure/mlops/startup/README.md) routes these lines to a partitioned BigQuery dataset with a retention limit |
| Runtime | Non-root user, no build tools in the final stage, works with a read-only root filesystem |

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| `data/train.csv` | Committed (small datasets). For a demo: `uv run python scripts/make_synthetic_data.py --rows 5000 --out data/train.csv` |
| `metrics/baseline.json` | Metrics of the production model; absent before the first release (floors only) |
| `params.yaml`, `data/schema.json`, `metrics/thresholds.json` | As in this folder; changes are code-reviewed |
| GCP variables | Same as [DevOps — Startup](../../devops/startup/README.md#62-github-repository-variables) |

---

## 6. One-time setup

1. Google Cloud: Artifact Registry repository, deploy and runtime service accounts, a Workload Identity provider restricted to this repository and `main`, the Cloud Run service (`no_traffic` needs an existing one) and the prediction-log dataset. All of it is Terraform in [MLOps · Startup infrastructure](../../../infrastructure/mlops/startup/README.md); its `github_variables` output is the list of repository variables, under these names.
2. Ruleset on `main`: require PR review and the `Lint & tests`, `Data contract` and `Train, evaluate, gate` checks.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Gate blocks a PR | Read the table in the job summary. Fix the model or features, or, if the floor itself is wrong, change `metrics/thresholds.json` in a reviewed PR. |
| New data arrives | Replace `data/train.csv` in a PR: the contract and the gate run on it. |
| Model misbehaves in production | `gcloud run services update-traffic … --to-revisions=<previous>=100`: the previous revision contains the previous model. |
| After each release | Commit the printed metrics as `metrics/baseline.json`. Scale-up automates this with a model registry. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| Model inside the image | Image downloads the model at start-up | One digest = one deployable unit; no runtime dependency on a bucket; rollback is a traffic switch. |
| Train in CI on hosted runners | Notebook on a laptop | Reproducible (locked env, seeded split), reviewed, logged. |
| Baseline file in Git | Model registry | Zero infrastructure. The manual commit step is the price, removed at Scale-up. |
| Gate on floors *and* regression | Floors only | Floors alone allow slow decay release after release. |

---

## 9. When to move to the next tier

- The dataset no longer belongs in Git → **DVC** with object storage.
- You run many experiments and need to compare them → **MLflow tracking**.
- You want "production model" to be a registry alias, not a file → **model registry, champion/challenger**.
- Data changes on a schedule → **scheduled retraining**.
- Product wants a **staging** model and an **approval** before production.

---

## 10. Validation and known limitations

**Validated:**

- `actionlint`, `shellcheck` and `zizmor` (no findings), with all actions SHA-pinned.
- `uv lock` / `uv sync --locked` with uv 0.13.16 resolution, `ruff check` and `ruff format --check` clean, and **13/13 pytest** tests passing.
- The whole chain executed locally: synthetic data → contract → train → evaluate → gate (pass, and both block cases) → model card → uvicorn → smoke test.
- The serving image was built and run read-only, and the smoke test passed against it.

**Run end to end** on 2026-12-21, on a new Google Cloud project, by following the [tutorial](../../../infrastructure/mlops/startup/TUTORIAL.md): [cyberpunk042/mlops-startup-demo](https://github.com/cyberpunk042/mlops-startup-demo) holds the runs and their logs. Lint and tests, the data contract, training, evaluation and the gate, the build by digest, a deploy with no traffic, the smoke test on the candidate's own URL (`/health`, one prediction, one refused input) and the traffic shift all passed on the first run, with the same scores as on a laptop. The prediction reached BigQuery about two minutes later. A pull request then recorded the production baseline, and the gate compared against it (no change, Δ +0.0000).

**Limitations:**

- The synthetic data is a stand-in. Its signal strength was set so that the example model reaches a realistic AUC of about 0.84; real thresholds must come from your business case.
- Hosted runners have no GPU. This tier is for models that train in minutes on CPU.
- `joblib` is pickle-based (see §4).

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ml-ci-cd.yml`](./.github/workflows/ml-ci-cd.yml) | The pipeline |
| [`src/churn/`](./src/churn/train.py) | `data.py` (contract), `train.py`, `evaluate.py`, `serve.py` (FastAPI) |
| [`scripts/check_metrics.py`](./scripts/check_metrics.py) | Metric gate with Markdown report |
| [`scripts/model_card.py`](./scripts/model_card.py) | Model card generator |
| [`scripts/smoke_test.sh`](./scripts/smoke_test.sh) | Health, prediction and validation checks against a deployed revision |
| [`scripts/make_synthetic_data.py`](./scripts/make_synthetic_data.py) | Reproducible demo data (with optional drift) |
| [`tests/`](./tests/test_gate.py) | Contract, gate and API tests |
| [`params.yaml`](./params.yaml), [`data/schema.json`](./data/schema.json), [`metrics/thresholds.json`](./metrics/thresholds.json) | Parameters, data contract, release criteria |
| [`pyproject.toml`](./pyproject.toml), [`uv.lock`](./uv.lock) | Locked environment |
| [`Dockerfile`](./Dockerfile), [`.dockerignore`](./.dockerignore) | Serving image with the model inside |
