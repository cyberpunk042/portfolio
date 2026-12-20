# MLOps — Enterprise: signed, fair and reviewed models, released as GitOps canaries

**What this is.** The machine-learning release pipeline for a large organisation whose models affect customers and are audited. It:

- trains on the company's own runners with GPUs (the small example model does not need one; §3.2);
- blocks models that are less accurate, or unfair to an age group;
- signs the model files, and has a model-risk team approve each release;
- sends 10 % of production traffic to the new model before the rest;
- retrains automatically when production data drifts away from the training data.

**The problem it solves.** At this size, "the model passed its tests" is not enough. An auditor or regulator can ask, for any prediction: which exact model file made it, who built it from which code and data, whether it was checked for fairness, and who accepted the risk. A model can also be accurate overall yet systematically miss one group of customers. And a release that misbehaves in production must be stopped quickly, before it reaches everyone. The [Scale-up](../scaleup/README.md) tier, which this one builds on, answers none of these.

**How it works**, in six steps:

1. **Check, train and judge.** On the training runners, the [Scale-up](../scaleup/README.md) steps run: data check, training, and comparison with the production model on the same rows. A fairness gate then checks that the model finds customers about to leave about equally well in every age band, and blocks it when the evidence is not strong enough to tell.
2. **Sign and record.** The model and its reports are bundled, signed with the workflow's identity, and given a signed record of how and where they were built. The bundle is registered in MLflow.
3. **Build only from verified files.** Before the container image is built, the signature and the build record are checked again. A file that was swapped in the registry or the bucket fails here.
4. **Staging, then a human decision.** The pipeline writes the new image into the staging folder of a GitOps repository; Argo CD deploys it to Kubernetes, and a runner inside the cluster waits until it is ready and tests it. The model-risk team then approves or rejects, and the name of the approver is written onto the model's record.
5. **Production, 10 % first.** Production receives the new model as a canary taking 10 % of traffic. After it has served traffic for a while, someone runs `ml-canary.yml`. If the canary has had enough requests, it compares their error rate and response time with the current model's. Then it sends the canary 100 % of traffic, or 0 % to roll it back. With too few requests it changes nothing.
6. **Watch for drift.** Every night, yesterday's production inputs are compared with the data the current model was trained on. If too many features have shifted, a new release starts with fresh data, and it goes through every step above.

**What you need:**

- a Google Cloud organisation with a Kubernetes cluster for GPU training runners;
- a serving cluster with KServe, Argo CD and Prometheus;
- an MLflow registry, a GitOps repository, and a model-risk team in GitHub (§6).

The [infrastructure stack](../../../infrastructure/mlops/enterprise/README.md) creates the cloud side.

**What you get:**

- for any prediction, proof of which signed bytes made it, from which code and data, checked for fairness and approved by whom;
- a production release that reaches 10 % of traffic first;
- a rollback in minutes.

> **Size:** 150+ engineers, an ML platform team, a model risk function, models that affect customers and are subject to audit.
> **Goal:** for any prediction served in production, you can prove:
> - which bytes made it;
> - who built them, from which code and data;
> - that the model was checked for fairness, and who approved it.
>
> And you can roll it back in minutes.
>
> **Platform:** GitHub Actions with self-hosted runner groups, DVC on GCS, MLflow registry, Sigstore, KServe on Kubernetes synced by Argo CD, Prometheus.

This tier keeps everything from [Scale-up](../scaleup/README.md): DVC, champion/challenger on the same rows, the registry aliases and skops. It adds seven controls:

| Control | What it answers | Where |
|---|---|---|
| **GPU runner groups** | "Can our real models train in CI, safely?" | `runs-on: group: ml-training` (§3.2) |
| **Fairness gate** | "Does the model find churners equally well in every age band?" | [`scripts/check_fairness.py`](./scripts/check_fairness.py) (§3.3) |
| **Model signing** | "Are these the exact bytes CI evaluated?" | OpenSSF `model_signing`, Sigstore keyless (§3.4) |
| **Model provenance** | "Which workflow, commit and runner produced them?" | `actions/attest-build-provenance` (§3.4) |
| **Governance approval** | "Who accepted the risk?" | `model-risk-review` environment; approver recorded on the version (§3.6) |
| **GitOps canary** | "What happens to 10 % of traffic before 100 %?" | KServe `canaryTrafficPercent`, Prometheus analysis (§3.7) |
| **Drift monitoring** | "Has the world moved away from the training data?" | Nightly Evidently check that starts retraining (§3.8) |


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what runs, on which event | §2 |
| Understand the GPU runners | §3.2 |
| Understand the fairness gate and its numbers | §3.3 |
| Understand signing and how `build` checks it | §3.4, §3.5 |
| Follow a release through staging, approval and the canary | §3.6, §3.7 |
| Understand drift and automatic retraining | §3.8 |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/mlops/enterprise/TUTORIAL.md) |
| Run it day to day, including rollbacks | §7 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| ML (machine learning), MLOps (machine-learning operations), AI (artificial intelligence) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. A responsible-AI function reviews the risks of such systems. |
| Pull request (PR; plural PRs) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration), CD (continuous delivery) | CI checks every change automatically; CD deploys it. Argo CD is the tool that does the deploying here. |
| Champion, challenger | The model in production, and the new candidate. Both are scored on the same held-out rows (inherited from [Scale-up](../scaleup/README.md)). |
| DVC (Data Version Control), GCS (Google Cloud Storage) | DVC versions training data outside Git; the data sits in a GCS bucket. |
| MLflow registry | Where numbered model versions are stored, with movable labels such as `@champion`. |
| Self-hosted runner group, ephemeral runner | Machines you run yourself for GitHub Actions jobs, grouped by purpose (`ml-training` with GPUs, `ml-deploy` inside the cluster). Ephemeral: each runs one job and is then destroyed. |
| Recall, equal opportunity | Recall: the share of customers who really leave that the model finds. Equal opportunity: recall should be about the same in every group. |
| Confidence interval, bootstrap | A range that probably contains the true value, here 90 %. The bootstrap estimates it by recomputing the gap on 1,000 random resamples of the evaluation rows. |
| Gate results: PASS, BLOCKED (and DRIFT for the drift check) | What each gate prints. PASS (may continue), BLOCKED (stopped), DRIFT (retraining requested). |
| Model signing, Sigstore | A cryptographic signature over every file of the release bundle. Sigstore issues a short-lived certificate for the workflow's identity and records the signature in a public log, so there is no key to store. |
| Provenance, SLSA (Supply-chain Levels for Software Artifacts) | A signed statement of which repository, commit, workflow and runner built a file. SLSA is the framework that defines it. |
| OIDC (OpenID Connect) | The short-lived token GitHub gives each job, proving which repository, workflow and branch it runs from; used for signing and for cloud access. |
| KMS (Key Management Service) | A cloud service that holds signing keys; an alternative to keyless signing (§4). |
| GitOps, overlay, GitHub App | The deployment is a folder in a separate Git repository; an overlay is the per-environment part of it. The pipeline writes there with a short-lived GitHub App token, and Argo CD applies what Git says. |
| Kubernetes, GKE (Google Kubernetes Engine), CRD (CustomResourceDefinition; plural CRDs) | Kubernetes runs containers across a cluster; GKE is Google's managed version. A CRD is a new kind of object added by a tool, such as KServe's InferenceService. |
| KServe, InferenceService, Knative | KServe serves models on Kubernetes; an InferenceService is one model deployment. In Serverless mode it uses Knative, which splits traffic between revisions. |
| Canary | A new version that receives a small share of real traffic (10 %) while the old one keeps the rest, so a problem affects few customers. |
| Prometheus, PromQL, p95, 5xx, pp | Prometheus stores metrics; PromQL is its query language. p95: the response time 95 % of requests beat. 5xx: server-error responses. pp: percentage points. |
| Drift, Evidently | Drift: production inputs no longer look like the training data. Evidently is the library that measures it, feature by feature. |
| K-S (Kolmogorov-Smirnov) test, chi-square, Wasserstein, Jensen-Shannon | Statistical comparisons Evidently picks by sample size (§3.8). |
| Model card | A short document written with every model: purpose, data, scores, fairness table, limits and training machine. |
| HTML (the web page format), CLI (command-line interface), UTC (Coordinated Universal Time) | The drift report format, the `model_signing` tool, and the time zone of the schedules. |
| CODEOWNERS (the code owners file) | A GitHub file naming who must approve changes to each path. |
| ROC (receiver operating characteristic) AUC (area under the curve) | How well the model ranks customers who leave above those who stay, from 0.5 (guessing) to 1.0. |

---

## 1. Who this is for

| You are… | This tier fits when… |
|---|---|
| A regulated company (finance, insurance, health, telecom) | Model decisions affect customers and auditors ask for evidence |
| A company with a central ML platform | Models are served on Kubernetes by a platform team, through GitOps |
| A team with a model risk or responsible-AI function | Releases need a documented, attributable approval |

If none of this applies, [Scale-up](../scaleup/README.md) is cheaper to run and easier to change.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  subgraph REL["ml-release.yml"]
    C[ci] --> T["train · GPU group<br/>repro · metric gate · fairness gate<br/>sign · attest · register"]
    T --> B["build<br/>verify signature + attestation<br/>image + provenance"]
    B --> S[staging<br/>GitOps 100 %]
    S --> V[verify-staging<br/>in-cluster: Ready · smoke]
    V --> R{{model-risk-review<br/>approval}}
    R --> P[production<br/>GitOps canary 10 %]
  end
  P -.-> K["ml-canary.yml<br/>Prometheus analysis<br/>→ 100 % + @champion<br/>or → 0 %"]
  D["drift.yml (nightly)<br/>Evidently vs champion's data"] -.->|drift| REL
```

| Workflow | Trigger | Result |
|---|---|---|
| [`ml-ci.yml`](./.github/workflows/ml-ci.yml) | Pull request | Quality, reproduce, metric gate and fairness gate, on the training runner group |
| [`ml-release.yml`](./.github/workflows/ml-release.yml) | Merge to `main` (model paths), Mondays 03:41 UTC, `drift.yml`, manual | A signed, attested, reviewed model in production as a 10 % canary |
| [`ml-canary.yml`](./.github/workflows/ml-canary.yml) | Manual, after the canary has served traffic | Promote to 100 % and `@champion`, or roll back to 0 % |
| [`drift.yml`](./.github/workflows/drift.yml) | Daily 02:17 UTC | Drift report; on drift, starts `ml-release.yml` with fresh data |

---

## 3. Job-by-job walkthrough

### 3.1 `quality`

The same as Scale-up, with all dependency groups installed (`--all-groups`). There are **30 tests**, covering:
- the data contract, the metric gate and the API;
- the skops allow-list;
- the registry lifecycle (including release bundles, lineage and tags) against a real MLflow server;
- the **fairness gate** (4 tests), the **drift check** (5 tests) and the **canary analysis** (6 tests, against a stub Prometheus HTTP API).

### 3.2 Runner groups: `ml-training` and `ml-deploy`

```yaml
runs-on:
  group: ml-training
  labels: [self-hosted, linux, x64, gpu]
```

| Group | Runs | Must be |
|---|---|---|
| `ml-training` | `reproduce` (PRs from this repository), `train` | **Ephemeral** (Actions Runner Controller, one job per pod), GPU node pool, restricted to this repository. It is **not** restricted to selected workflows: GitHub matches them on a pinned ref (`ml-ci.yml@refs/heads/main`), and a pull request runs on `refs/pull/<n>/merge`, so the restriction would refuse every `reproduce` job. It has no cloud identity of its own: credentials come from OIDC per job, and the trainer identity accepts `main` only. |
| `ml-deploy` | `verify-staging`, `ml-canary.yml` analysis | Ephemeral, in the cluster's network, restricted to `ml-release.yml` and `ml-canary.yml` on `main`; a Kubernetes ServiceAccount with `get` on `inferenceservices` in `churn-staging` / `churn-production` only; reaches Prometheus. |

The `train` job records the runner and the accelerator (`nvidia-smi`) in the model card. With `vars.ML_REQUIRE_GPU == 'true'`, it **fails** on a runner without a GPU, so a mislabelled runner cannot silently train a GPU model on CPU.

**Honest note:** the example model (gradient-boosted trees in scikit-learn) does not use a GPU. The runner group, preflight and isolation are what this tier demonstrates. A PyTorch or XGBoost model uses the same job unchanged. `zizmor --persona auditor` reports the four self-hosted jobs, as intended; the table above is the mitigation.

### 3.3 The fairness gate

[`metrics/fairness.json`](./metrics/fairness.json), owned by the model risk team through [`CODEOWNERS`](./.github/CODEOWNERS):

| Rule | Criterion |
|---|---|
| **Equal opportunity** | The recall gap between age bands is within **0.10**, judged on a **90 % bootstrap confidence interval** (1,000 resamples within each group, fixed seed) |
| No group left out | Every group's recall ≥ 0.45 |
| Selection balance | Lowest / highest selection rate ≥ 0.75 |
| Enough evidence | ≥ 100 actual churners per group in the held-out rows |

`age_band` is **never a model input**. It is kept in the held-out rows only to measure this.

**Why equal opportunity?** The model triggers retention offers, which are a benefit. The harm to avoid is a group whose churners are systematically *not found*, so recall (the true-positive rate) must be similar across groups.

**Why a confidence interval?** This was learned while building the example. The first version compared the point estimate with 0.10, and it **blocked a model that is fair by construction**: the synthetic data has no age effect at all. With about 90 churners per group, a recall gap has a standard error of about 0.07, and the maximum-minus-minimum of three noisy recalls is biased upward. The gate now makes a three-way decision on the interval:

| Interval of the recall gap | Verdict |
|---|---|
| Upper bound ≤ 0.10 | **within**: pass |
| Lower bound > 0.10 | **exceeded**: blocked, the model is demonstrably unfair |
| Spans 0.10 | **inconclusive**: blocked, more evaluation data needed (fails closed) |

**Measured** (ROC AUC on the same held-out rows; the generator has no age effect except in the last row):

| Training data | ROC AUC | Recall by age band (18-29 / 30-49 / 50+) | Gap, 90 % interval | Verdict |
|---|---|---|---|---|
| 5,000 rows | 0.838 | 0.549 / 0.674 / 0.548 | 0.126, [0.061, 0.287] | **BLOCKED**: inconclusive, and only 51 churners in one group |
| 20,000 rows | 0.875 | 0.612 / 0.651 / 0.693 | 0.081, [0.026, 0.150] | **BLOCKED**: inconclusive |
| 100,000 rows | 0.874 | 0.638 / 0.657 / 0.643 | 0.019, [0.008, 0.056] | **PASS** |
| 100,000 rows; 12 % of 50+ customers churn for a reason the features cannot see | 0.839 | 0.676 / 0.649 / **0.485** | 0.191, [0.163, 0.221] | **BLOCKED**: exceeded |

Two lessons from these numbers:
- **An enterprise fairness claim needs enterprise-sized evaluation data.** At 5,000 rows the honest answer is "we cannot tell", and the gate says so instead of guessing.
- **The biased model in the last row passes the ROC AUC floor, and its selection rates are almost equal (ratio 0.955).** A demographic-parity check would have approved it. Equal opportunity caught that older churners are found 19 points less often.

The report (per-group table plus rules) is written to the job summary and appended to the model card.

### 3.4 Signing and provenance: the release bundle

After both gates pass, `train` assembles `release/`:
- `model.skops`;
- `metrics.json`, `fairness.json`, `training.json`;
- `MODEL_CARD.md`;
- `train.csv.dvc`, `dvc.lock`.

It then makes three cryptographic statements about the bundle:

| Step | Tool | Statement |
|---|---|---|
| **Sign** | `model_signing sign sigstore release --use_ambient_credentials` (OpenSSF model signing 1.1.1) | "These exact files, as one unit, were signed by `ml-release.yml` on `refs/heads/main`." Keyless: the certificate comes from Sigstore's Fulcio via the job's OIDC token, and the signature is recorded in the Rekor transparency log. |
| **Verify immediately** | `model_signing verify sigstore … --identity <workflow@main> --identity_provider https://token.actions.githubusercontent.com` | Proves the signature verifies under the identity policy that `build` will enforce |
| **Attest** | `actions/attest-build-provenance` on `release/*` | SLSA provenance per file: repository, commit, workflow, trigger and runner, stored by GitHub |

The bundle and its signature (`release/model.sig`, which `model_signing` excludes from the digest) are logged to the MLflow run. The version is registered as `@challenger`, with the tags `trigger` (push, schedule or drift reason) and `signer`.

**Verified locally** (key mode, because keyless needs GitHub's OIDC token):
- sign → register in a real MLflow server → `download-release` → verify: **OK**;
- the same after appending one byte to `MODEL_CARD.md`: **fails** (`Hash mismatch for 'MODEL_CARD.md'`);
- with another signer's public key: **fails**;
- an extra file added to the directory: **fails** (`Extra files found`).

**Found while building:** model-signing 1.1.1 imports pyOpenSSL without declaring it, so the CLI crashed with `No module named 'OpenSSL'` in the clean, locked environment. [`pyproject.toml`](./pyproject.toml) adds `pyopenssl` explicitly, with that explanation.

### 3.5 `build`: trust nothing the registry says

1. `registry.py download-release` fetches the bundle of the version `train` registered.
2. `model_signing verify sigstore` with the **exact identity** `https://github.com/<org>/<repo>/.github/workflows/ml-release.yml@refs/heads/main`.
3. `gh attestation verify release/model.skops --signer-workflow <repo>/.github/workflows/ml-release.yml --source-ref refs/heads/main`.
4. Only then is `model.skops` copied into the image.
   - The image gets its own provenance attestation, pushed to Artifact Registry next to it.
   - The registry, MLflow or an operator with bucket access can replace a file, but cannot produce a valid signature from this workflow.

### 3.6 Staging, verification, model risk review

| Job | What happens |
|---|---|
| `staging` | [`scripts/gitops-commit.sh`](./scripts/gitops-commit.sh) pins the image digest and model version in `apps/churn/overlays/staging`, commits as the GitOps GitHub App (short-lived token; `gh auth setup-git`, so no token in `.git/config`), and retries the push on conflicts. Idempotent. |
| `verify-staging` | In-cluster runner. [`scripts/wait-for-isvc.sh`](./scripts/wait-for-isvc.sh) waits until Argo CD has synced **and** KServe reports the digest Ready: live image ends with `@digest`, `observedGeneration` is current, latest created = latest ready revision, and `Ready=True`. Then [`smoke_test.sh`](./scripts/smoke_test.sh) runs against the internal URL. |
| `risk-review` | The `model-risk-review` environment requires the model risk team. On approval, the job reads **who approved** from the GitHub API (`/actions/runs/{id}/approvals`) and writes `risk_review_approved_by` and `risk_review_run` onto the model version in MLflow. The approval becomes part of the model's record, not only of the CI log. |

Reviewers see everything on the run page:
- the model card with the fairness table and training environment;
- the metric gate against the champion;
- the staging smoke test;
- the signer identity.

### 3.7 Production canary and `ml-canary.yml`

`production` commits the new digest to the production overlay with `canaryTrafficPercent: 10`. KServe (Serverless mode) then splits traffic: 10 % to the new revision, 90 % to the last rolled-out one.

`ml-canary.yml` (manual, after the canary has served traffic; `mode: auto`):

1. Confirms production runs the expected model version (`ml.model/version` annotation).
2. Reads the canary and stable revision names from the InferenceService's traffic status.
3. [`scripts/canary_analysis.py`](./scripts/canary_analysis.py) queries Prometheus with the PromQL in [`deploy/canary-analysis.json`](./deploy/canary-analysis.json):

   | Check | Rule |
   |---|---|
   | Enough traffic | Canary served ≥ 200 requests in 30 minutes; otherwise **wait** (nothing changes) |
   | Errors | Canary 5xx rate ≤ 1 % **and** ≤ stable + 0.5 pp |
   | Latency | Canary p95 ≤ 1.25 × stable p95 |

4. **promote**: `canaryTrafficPercent: 100`, then the registry moves `@champion` to this version (and the old one to `@previous`).
   **rollback**: `canaryTrafficPercent: 0`, so all traffic returns to the previous revision.
   Either way, the version is tagged `canary_result`.

Tested cases:

| Case | Expected | Result |
|---|---|---|
| Healthy canary | promote | ✅ |
| 3 % errors | rollback | ✅ |
| p95 400 ms vs 100 ms | rollback | ✅ |
| 50 requests | wait | ✅ |
| No series at all | wait, never promote | ✅ |
| A namespace containing PromQL injection | refused | ✅ |

`mode: rollback` is the incident lever: no analysis, 0 % immediately.

The Knative metric names (`revision_app_request_count`, `revision_app_request_latencies`) are the documented queue-proxy metrics. Some distributions export them without the `revision_` prefix, which is why the queries live in a reviewed config file, not in code.

### 3.8 `drift.yml`: drift starts retraining

1. **Reference:** the champion's own training data. `registry.py lineage --alias champion` downloads the DVC pointer logged with that version, then `dvc pull`. Comparing with whatever data is in Git today would be wrong after a scheduled refresh.
2. **Current:** yesterday's production inputs (`dvc get-url $INFERENCE_SAMPLE_PREFIX/<day>.csv`), exported by the platform from the KServe request logger.
3. [`scripts/drift_check.py`](./scripts/drift_check.py) runs Evidently 0.7's `DataDriftPreset` on the model features, writes `drift.json` and the HTML report (kept 90 days), and appends a table to the summary.
4. On drift, it runs `gh workflow run ml-release.yml -f refresh_data=true -f reason="drift <day>: <share>"`. `GITHUB_TOKEN` is allowed to start `workflow_dispatch` runs. The resulting model still passes every gate, the risk review and the canary.

**Found while building:** Evidently chooses the statistical test by sample size.
- At 1,000 rows or fewer it uses K-S and chi-square, and drift means a p-value **below** 0.05.
- Above 1,000 rows it uses Wasserstein and Jensen-Shannon distances, and drift means a value **at or above** 0.1.

Reading every value as a distance would invert the small-sample verdicts. The script handles both, and the tests run both regimes (800 and 2,000 rows).

**Measured** (reference 20,000 rows, production sample 3,000 rows):

| Production population | Features drifted | Verdict |
|---|---|---|
| Same as training | 0 % | no drift |
| Mild shift (`--drift 0.1`) | 20 % (tenure only) | no drift: below the 50 % trigger, but visible in the report |
| Strong shift (`--drift 0.25`) | 80 % (all but region) | **DRIFT: retraining requested** |

"Cannot decide" (fewer than 500 production rows, a missing column, or an unreadable file) **fails the run** (exit 2). An empty export is never reported as "no drift".

---

## 4. Security model

| Concern | Control |
|---|---|
| Model tampering (registry, bucket, insider) | Signed release bundle; signature **and** provenance verified with an exact workflow identity before build |
| Deserialization | skops with a reviewed allow-list (Scale-up), on signed bytes |
| Self-hosted runners | Ephemeral, grouped, repository-restricted (`ml-deploy` also workflow-restricted, §3.2); no fork PRs; no node identity; no dependency caches |
| Cloud access | OIDC only. Reader (PRs, build, drift) and trainer (train, approvals, promotion) service accounts. Trainer bound to `refs/heads/main`. |
| GitOps writes | GitHub App token scoped to the GitOps repository, `contents: write` only, minted per job |
| Who changes the rules | `CODEOWNERS` on thresholds, fairness, drift, canary criteria and the skops allow-list |
| Approvals | `model-risk-review` (model risk team) and `production` (branch-restricted) environments; approver recorded on the model version |
| Supply chain | `uv.lock` + `--locked`; credentialed jobs install only the needed group; actions pinned by SHA; Dependabot with cooldown |

**Things to decide consciously:**

- **Public transparency log.** Keyless signing writes an entry to the public Rekor log. That entry contains the signing identity, which includes the repository name. If your repository names are confidential:
  - run a private Sigstore instance (`model_signing --trust_config`); or
  - sign with a KMS-backed certificate (`model_signing sign certificate` / `pkcs11-certificate`).

  GitHub's `attest-build-provenance` already uses GitHub's private Sigstore instance for private repositories.
- **Self-hosted provenance.** The model's attestation comes from a self-hosted runner. `gh attestation verify --deny-self-hosted-runners` would reject it, so the trust in that runner group is part of your SLSA story. The **image** attestation comes from a GitHub-hosted runner.
- **Private repositories:** artifact attestations need GitHub Enterprise Cloud.

---

## 5. Repository contract

As in [Scale-up §5](../scaleup/README.md#5-repository-contract), plus:

| Item | Expectation |
|---|---|
| [`metrics/fairness.json`](./metrics/fairness.json), [`metrics/drift.json`](./metrics/drift.json), [`deploy/canary-analysis.json`](./deploy/canary-analysis.json) | Owned by model risk / SRE (`CODEOWNERS`) |
| [`gitops-repo/`](./gitops-repo/apps/churn/base/inferenceservice.yaml) | Layout for `apps/churn` in the **separate** GitOps repository. It follows the same `apps/<app>/overlays/<env>` convention as [DevOps — Enterprise](../../devops/enterprise/README.md#36-the-gitops-repository), so the platform's existing ApplicationSet picks it up. |
| `.github/actionlint.yaml` | Declares the `gpu` runner label |

### 5.1 Variables

The Scale-up variables, plus:

| Variable | Example |
|---|---|
| `ML_REQUIRE_GPU` | `true` |
| `GITOPS_APP_CLIENT_ID` (variable) and `GITOPS_APP_PRIVATE_KEY` (**secret**) | GitHub App with `contents: write` on the GitOps repository |
| `GITOPS_REPOSITORY` | `platform-deployments` |
| `PROMETHEUS_URL` | `http://prometheus-operated.monitoring.svc:9090` (in-cluster) |
| `INFERENCE_SAMPLE_PREFIX` | `gs://ml-prod-inference/churn` |

---

## 6. One-time setup

[MLOps · Enterprise infrastructure](../../../infrastructure/mlops/enterprise/README.md) builds this as Terraform and sets the variables of §5.1 under these names (a unit test fails if they drift). It covers steps 2, 5 and 6 entirely, and the infrastructure of step 1; Scale-up's first data import stays manual. For steps 3 and 4 it creates Argo CD, the namespaces and the inference bucket. KServe and the request-log exporter are delivered through the GitOps repository (infrastructure README §6.5). The steps, for reference:

1. Everything in [Scale-up §6](../scaleup/README.md#6-one-time-setup).
2. **Runner groups** `ml-training` (GPU node pool) and `ml-deploy` (in-cluster) with Actions Runner Controller:
   - ephemeral runners;
   - access limited to this repository; `ml-deploy` also to the named workflows (§3.2).
3. **KServe** in Serverless mode on the serving cluster, and Argo CD watching the GitOps repository.
4. **Request logging:** KServe `logger` (or your gateway) exports the day's request features to `INFERENCE_SAMPLE_PREFIX/<YYYY-MM-DD>.csv`.
5. **Environments:**
   - `staging`;
   - `model-risk-review` with required reviewers = the model risk team, "prevent self-review" on;
   - `production` restricted to `main`.
6. **Rulesets** on `main`: required checks `Lint & tests` and `Reproduce, compare with champion, fairness`; require review from Code Owners.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Fairness gate **inconclusive** | Evaluate on more data, for example a larger held-out fraction or a dedicated fairness evaluation set. Do **not** widen the limit to make it pass. |
| Fairness gate **exceeded** | A model problem. Look at the per-group table: which group's churners are missed, and which features fail to represent them. |
| Canary analysis says **wait** | Not enough traffic yet. Run `ml-canary` again later; nothing has changed. |
| Production incident on a new model | `ml-canary` with `mode: rollback`. Traffic returns to the previous revision as soon as Argo CD syncs (seconds to a few minutes). |
| Drift run failed with exit 2 | The export is missing or too small. Fix the export; the check never says "no drift" on no data. |
| Audit: "show me how prediction X was made" | Model version (`ml.model/version` on the InferenceService) → MLflow version tags (`git_sha`, `data_md5`, `run_id`, `risk_review_approved_by`, `canary_result`) → signed bundle (`model_signing verify`) → `gh attestation verify` → `lineage/train.csv.dvc` → `dvc pull` |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| Sign a **bundle** (model, metrics, fairness, card, lineage) | Sign the model file only | The approval is about the model *and* its evidence; editing the card or metrics after the fact must break verification. |
| OpenSSF model signing + GitHub attestation | Only one of them | Signing proves integrity under an identity policy, portable outside GitHub. The attestation adds SLSA build context. Each is verified independently. |
| Fairness on a confidence interval, failing closed when inconclusive | Point estimate | A point estimate blocks fair models and passes unfair ones at realistic sample sizes (measured, §3.3). |
| Equal opportunity | Demographic parity | The model allocates a benefit; missed churners are the harm. The biased example passed parity and failed equal opportunity. |
| Approver recorded on the **registry version** | Only in GitHub | The registry is where auditors look for the model; the CI log has its own retention. |
| KServe canary + explicit analysis workflow | Argo Rollouts / Flagger with automatic analysis | KServe's canary is native to InferenceService. A manual-but-automated decision keeps a person in the loop for model changes; Flagger is the next step if you want it fully unattended. |
| Drift → **retraining run**, not auto-deploy | Auto-promote the retrained model | Drift says the data moved, not that a new model is better. Every gate and the review still apply. |

---

## 9. Beyond this tier

- **Online evaluation:** delayed labels (did the customer churn?) joined back to predictions, with a **performance** drift check rather than only input drift.
- **Automated canary progression** (Flagger, or Argo Rollouts for raw Deployments) with the same Prometheus criteria.
- **Shadow deployments** (KServe can mirror traffic) for models whose errors are expensive.
- **Model inventory** feeding your governance tooling from MLflow tags.

---

## 10. Validation and known limitations

**Validated:**

- `actionlint` (with the `gpu` label declared), `shellcheck` on every script, and `zizmor` with no findings. The auditor persona reports only the four intended self-hosted jobs.
- `uv lock` / `uv sync --locked --all-groups` (DVC 3.67.1, mlflow-skinny 3.18.1, fairlearn 0.15.0, model-signing 1.1.1, sigstore 4.6.0, Evidently 0.7.23, skops 0.16.0, scikit-learn 1.10.0), `ruff` clean, **30/30 pytest** tests.
- The fairness gate on real trained models at 5k, 20k and 100k rows, plus a genuinely biased case (§3.3).
- Drift at three shift levels (§3.8), and both statistical regimes in tests.
- Signing round trip through a real MLflow server, and three tampering cases (§3.4).
- KServe manifests: `kustomize build` for both overlays, and `kubeconform -strict` against the KServe CRD schema (datree CRDs-catalog). A negative test (`canaryTrafficPercent: "ten"`) is rejected.
- [`gitops-model.sh`](./scripts/gitops-model.sh):
  - release staging, release production with a 10 % canary, traffic 100, traffic 0;
  - five invalid inputs, all rejected with exit 2.
- [`gitops-commit.sh`](./scripts/gitops-commit.sh) against a local bare repository with `gh` stubbed: bot identity, trailers, and an idempotent re-run with no second commit.
- [`wait-for-isvc.sh`](./scripts/wait-for-isvc.sh) with a stubbed `kubectl`: ready on the third poll; a timeout and diagnostics on a wrong digest.

**Not executed end to end:**
- keyless signing and attestations (they need GitHub's OIDC);
- GitHub-hosted and self-hosted runs;
- GKE, KServe, Argo CD and Prometheus.

**Limitations:**

- `canaryTrafficPercent: 0` rollback leaves the new revision deployed with no traffic. Git still names the new digest until the next release; the `canary_result` tag records the decision.
- The example uses synthetic data; the fairness numbers demonstrate the method, not a real population.
- The serving image is the Scale-up one (FastAPI on KServe's custom-container path), not a KServe model server runtime. That keeps skops instead of the sklearn runtime's pickle loading.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/ml-ci.yml`](./.github/workflows/ml-ci.yml) | PR checks incl. fairness |
| [`.github/workflows/ml-release.yml`](./.github/workflows/ml-release.yml) | Train → sign → attest → register → verify → build → staging → risk review → canary |
| [`.github/workflows/ml-canary.yml`](./.github/workflows/ml-canary.yml) | Canary analysis and promote / rollback |
| [`.github/workflows/drift.yml`](./.github/workflows/drift.yml) | Nightly drift check that starts retraining |
| [`.github/CODEOWNERS`](./.github/CODEOWNERS), [`.github/actionlint.yaml`](./.github/actionlint.yaml) | Rule ownership; runner labels |
| [`scripts/check_fairness.py`](./scripts/check_fairness.py), [`metrics/fairness.json`](./metrics/fairness.json) | Fairness gate |
| [`scripts/drift_check.py`](./scripts/drift_check.py), [`metrics/drift.json`](./metrics/drift.json) | Drift check |
| [`scripts/canary_analysis.py`](./scripts/canary_analysis.py), [`deploy/canary-analysis.json`](./deploy/canary-analysis.json) | Canary analysis |
| [`scripts/gitops-model.sh`](./scripts/gitops-model.sh), [`scripts/gitops-commit.sh`](./scripts/gitops-commit.sh), [`scripts/install-kustomize.sh`](./scripts/install-kustomize.sh) | GitOps changes |
| [`scripts/wait-for-isvc.sh`](./scripts/wait-for-isvc.sh) | Rollout verification |
| [`scripts/registry.py`](./scripts/registry.py) | Registry incl. release bundles, lineage, tags |
| [`gitops-repo/apps/churn/`](./gitops-repo/apps/churn/base/inferenceservice.yaml) | KServe InferenceService base and overlays |
| [`dvc.yaml`](./dvc.yaml), [`src/churn/`](./src/churn/model_io.py), [`tests/`](./tests/test_fairness.py) | Pipeline, model code, tests |
| [`pyproject.toml`](./pyproject.toml), [`uv.lock`](./uv.lock), [`Dockerfile`](./Dockerfile) | Locked environment (`pipeline`, `monitoring`, `dev` groups) and serving image |
