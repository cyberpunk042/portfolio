# Tutorial · MLOps · Startup: from an empty repository to a gated model on Cloud Run, with a prediction log

**What you will have at the end.** One GitHub repository holding:

- a small churn model (training code, data contract, metric gate);
- its serving API;
- its Terraform code;
- two workflows.

Every pull request:

- checks the code and the training data;
- trains the model and judges it against fixed minimum scores and against the production model;
- shows the scores in the run's summary.

Every merge to `main`:

- ships the exact model that was judged, inside an image, to Cloud Run with no traffic;
- tests it, then sends it the traffic.

Every prediction the model makes is kept for 90 days in BigQuery, so you can ask later what the model saw and what it answered. No key is stored anywhere: GitHub signs in to Google Cloud with short-lived tokens.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/mlops/startup/README.md) and the [infrastructure README](./README.md) explain the gate, the image, the log and why each exists. This page gives the order to do things in, the command that gives every value, and how to check each step. Where the pipeline README's "One-time setup" lists Google Cloud resources to create, follow this page instead: Terraform creates them.

**Time and cost.** About an hour and a half the first time. Cloud Run scales to zero; Artifact Registry, the state bucket and BigQuery storage cost cents at this size. BigQuery bills queries by the data they read, and the log table is partitioned by day so that a one-week query reads one week. Section 11 removes everything.

**Who does what.** One person can do all of it:

| Role | Needed for | Rights |
|---|---|---|
| Google Cloud administrator | §4–§6 | **Owner** of the project, and a billing account to attach |
| GitHub repository administrator | §2, §7, §9 | **Admin** on the repository |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `gcloud`, `gh`, `terraform`, `uv`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| ML (machine learning), MLOps (machine-learning operations), churn | ML: software that learns a rule from examples. MLOps: training, checking, shipping and watching models as reliably as ordinary code. Churn is a customer cancelling; the model estimates how likely that is. |
| API (application programming interface) | The model's web interface: `POST /predict`, `GET /health`. |
| IAM (identity and access management) | Google Cloud's permissions. |
| Service account | A Google Cloud identity for a program rather than a person. |
| ADC (Application Default Credentials) | Where Google's libraries, Terraform included, find your sign-in on your machine. |
| OIDC (OpenID Connect), WIF (Workload Identity Federation) | GitHub gives each run a short-lived OIDC token naming its repository and branch; WIF lets Google Cloud accept it instead of a key. |
| ROC AUC (area under the receiver operating characteristic curve), precision, recall | The model's scores. AUC: how well it ranks leavers above stayers. Precision: of the customers it flags, how many leave. Recall: of those who leave, how many it flags. |
| Repository variable, environment | Non-secret settings read as `vars.NAME`; a named gate (here `infrastructure`, `production`) with its own rules. |
| Terraform state, bootstrap | Terraform's record of what it manages, kept in a Cloud Storage bucket; the part an administrator applies once by hand. |
| JSON (JavaScript object notation), SQL (structured query language) | The format of the variables, outputs and prediction lines; the language you query BigQuery with. |

---

## 1. Before you start

**Accounts.** A GitHub account; a Google Cloud account with a billing account.

**GitHub plan.** §2 creates a **private** repository. In a private repository, the environments and their `main`-only rule (§7.2), and the ruleset that protects `main` (§9), need GitHub Pro, Team or Enterprise: GitHub Free offers them in public repositories only. **Required reviewers** on an environment, an option this tutorial mentions, need a public repository unless you have GitHub Enterprise Cloud. On GitHub Free, create the repository with `--public` instead of `--private`: anyone can then read the code, but nothing secret is stored in it, because the workflows sign in to Google Cloud through OIDC. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools**, on your machine. Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Google Cloud CLI (`gcloud`, with `bq`) | any recent | [cloud.google.com/sdk](https://cloud.google.com/sdk/docs/install) | `gcloud --version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `uv` | 0.13 (the workflow pins 0.13.16) | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | `uv --version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

`uv` installs the right Python (3.13) itself.

---

## 2. Create the repository and put the code in it

```bash
gh auth login
gh repo create my-org/churn-model --private --clone
cd churn-model && git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
cp -R "$P/pipelines/mlops/startup/." .
rm catalog.yaml README.md        # the portfolio's page; write your own README
cp "$P/infrastructure/mlops/startup/.github/workflows/terraform.yml" .github/workflows/
cp -R "$P/infrastructure/mlops/startup/infra" .
```

The pipeline folder has no `.gitignore`; in the portfolio, the repository's own covers it. Yours needs one, or `git add -A` would commit the virtual environment and a locally trained model:

```bash
printf '%s\n' .venv/ artifacts/ .pytest_cache/ .ruff_cache/ __pycache__/ \
  .terraform/ tfplan terraform.tfvars > .gitignore
```

**The training data.** The pipeline trains on `data/train.csv`, committed to the repository, which is fine for small datasets. To try it out, generate the synthetic dataset the example was measured on:

```bash
uv sync --locked
uv run python scripts/make_synthetic_data.py --rows 5000 --out data/train.csv
```

Run the pipeline's checks locally. These are the commands `ml-ci-cd.yml` runs, in its order:

```bash
uv run --locked ruff check . && uv run --locked ruff format --check . && uv run --locked pytest
uv run --locked python -m churn.data data/train.csv data/schema.json
uv run --locked python -m churn.train --data data/train.csv --params params.yaml --out artifacts
uv run --locked python -m churn.evaluate --artifacts artifacts --out artifacts/metrics.json
uv run --locked python scripts/check_metrics.py artifacts/metrics.json metrics/baseline.json metrics/thresholds.json
```

The data check prints `Data contract OK:` with the row and column counts. Training writes `artifacts/model.joblib`, and the last command prints the gate's verdict. `artifacts/` stays out of Git: the image is always built from the model that CI trained and judged, never from one trained on a laptop. With your own data, keep the columns and types of `data/schema.json`, or change the schema in the same pull request.

**Do not push yet.** The workflows need the variables of §7 first.

---

## 3. Collect your values

```bash
cat > ~/mlops-startup.env <<'EOF'
export PROJECT_ID="churn-model-prod-123"          # 6–30 characters, globally unique; you choose it
export REGION="northamerica-northeast1"           # any Cloud Run region
export BILLING_ACCOUNT="000000-000000-000000"     # gcloud billing accounts list
export BUCKET="${PROJECT_ID}-tfstate"
export REPO="my-org/churn-model"
EOF
source ~/mlops-startup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `PROJECT_ID` | The project holding everything | You choose it | Bootstrap input `project_id`; variable `GCP_PROJECT_ID` |
| `REGION` | Where Cloud Run, the registry, the bucket and the log dataset live | `gcloud run regions list` | Bootstrap input `region`; variable `GCP_REGION` |
| `BILLING_ACCOUNT` | Pays for the project | `gcloud billing accounts list` | §4 only |
| `BUCKET` | Terraform's state | You choose it; globally unique | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What Google Cloud trusts. A repository name can be registered again by someone else; its ID cannot be reused | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `github_repository` |

The stack's other inputs come from the workflow itself, as `TF_VAR_*`. `github_repository_id` is the running repository's ID. `workload_identity_provider` and `terraform_service_account` come from the variables of §7. You set none of them by hand.

**Secrets: none.**

---

## 4. Create the project and sign in

```bash
gcloud auth login
gcloud projects create "$PROJECT_ID"
gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT"
gcloud config set project "$PROJECT_ID"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com storage.googleapis.com
gcloud auth application-default login
gcloud auth application-default set-quota-project "$PROJECT_ID"
```

The bootstrap enables the other APIs it needs (`infra/bootstrap/services.tf`); these three let it start. Terraform reads your sign-in from ADC, not from `gcloud`'s own.

**Check:**

```bash
gcloud config get-value project
```

It prints your project ID.

---

## 5. Create the state bucket

```bash
gcloud storage buckets create "gs://${BUCKET}" --project="$PROJECT_ID" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
```

**Check:**

```bash
gcloud storage buckets describe "gs://${BUCKET}" --format='value(name)'
```

It prints the bucket's name. The bootstrap adopts the bucket and turns on versioning.

---

## 6. Apply the bootstrap

The bootstrap creates:

- the trust between GitHub and Google Cloud;
- `tf-plan`, which only reads;
- `tf-apply`, for `main` only. At project level, it can grant a single role, `roles/run.developer`, to the deployer;
- the Cloud Logging service agent, the identity the prediction log writes to BigQuery with. Google creates it only on first use, and in a new project the stack's grant to it would fail before then.

```bash
terraform -chdir=infra/bootstrap init -backend-config="bucket=${BUCKET}"
terraform -chdir=infra/bootstrap apply \
  -var="project_id=${PROJECT_ID}" -var="region=${REGION}" -var="state_bucket=${BUCKET}" \
  -var="github_repository=$(gh api "repos/${REPO}" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')"
```

**Check:**

```bash
terraform -chdir=infra/bootstrap output -json github_variables
```

It prints seven values, among them `GCP_WIF_PROVIDER` and the two Terraform service accounts.
---

## 7. Configure GitHub

**7.1 Variables for the Terraform workflow**, from the bootstrap's outputs:

```bash
terraform -chdir=infra/bootstrap output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
```

**7.2 Two environments, from `main` only.** `infrastructure` gates applies, and `production` gates the model's deployment:

```bash
for env in infrastructure production; do
  gh api -X PUT "repos/${REPO}/environments/${env}" \
    -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
  gh api -X POST "repos/${REPO}/environments/${env}/deployment-branch-policies" -f name=main -f type=branch
done
```

**Check:** `gh variable list --repo "$REPO"` lists `GCP_PROJECT_ID`, `GCP_PROJECT_NUMBER`, `GCP_REGION`, `GCP_WIF_PROVIDER`, `TF_APPLY_SA`, `TF_PLAN_SA` and `TF_STATE_BUCKET`. To have someone approve each model release, add **Required reviewers** to `production` (they need a public repository, or GitHub Enterprise Cloud: see §1).

---

## 8. First push: the infrastructure

```bash
git add infra .github/workflows/terraform.yml
git commit -m "Infrastructure: registry, identities, model service, prediction log"
git push -u origin main
```

*Actions → terraform* checks the code (format, validate, tests, TFLint, Trivy), then applies it through `infrastructure`:

- the image registry `models`;
- the deployer `gha-deployer` and the runtime identity `churn-runtime`;
- the Cloud Run service `churn`, which first runs Google's sample image;
- the BigQuery dataset `churn_predictions`, and the log sink that fills it.

**Check:** the service's address shows Google's sample page.

```bash
gcloud run services describe churn --region="$REGION" --format='value(status.url)'
```

**Then hand the model pipeline its variables**, from the stack's outputs:

```bash
terraform -chdir=infra init -backend-config="bucket=${BUCKET}"
terraform -chdir=infra output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
```

This adds `CLOUD_RUN_RUNTIME_SA`, `CLOUD_RUN_SERVICE`, `GAR_REPOSITORY` and `GCP_DEPLOY_SA`. It also rewrites three variables with the same values. A test in the stack keeps this list equal to what `ml-ci-cd.yml` reads.

---

## 9. Second push: the model and its pipeline

```bash
git add -A
git commit -m "Churn model, data and pipeline"
git push origin main
```

*Actions → ml-ci-cd* runs:

1. `Lint & tests`;
2. `Data contract`;
3. `Train, evaluate, gate`. The job summary holds the scores and the model card. Before the first release, there is no `metrics/baseline.json`, so only the floors apply.
4. `Deploy model service`: the image holds that exact model. It is deployed with no traffic, the smoke test checks `/health`, one prediction and the refusal of invalid input, and then the revision gets 100 % of the traffic.

**Check:**

```bash
URL=$(gcloud run services describe churn --region="$REGION" --format='value(status.url)')
curl -s "$URL/health"; echo
curl -s -H 'content-type: application/json' "$URL/predict" \
  -d '[{"tenure_months":3,"monthly_charges":95,"support_tickets":5,"contract":"monthly","region":"eu"}]'; echo
```

The second command returns a `churn_probability` between 0 and 1.

**Record the production baseline.** The deploy job's last step prints the released model's metrics. Commit them as `metrics/baseline.json` in a pull request: from then on, the gate also refuses a model that scores worse than production.

**The prediction log.** A minute or two after your test prediction, its line is in BigQuery:

```bash
bq query --use_legacy_sql=false \
  "SELECT timestamp, jsonPayload.model_version, jsonPayload.churn_probability
   FROM \`${PROJECT_ID}.churn_predictions.run_googleapis_com_stdout\`
   WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)"
```

The sink creates the table on its first entry, so the table does not exist before the first prediction.

**Protect `main`.** *Settings → Rules → Rulesets → New branch ruleset*, on the default branch:

- **Require a pull request before merging**, with 1 approval (0 if you work alone, because GitHub does not let a pull request's author approve it);
- **Require status checks to pass**, with `Lint & tests`, `Data contract`, `Train, evaluate, gate` and `Format, validate, test, lint, scan`;
- **Block force pushes**.

From now on, retraining is a reviewed pull request.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| `Data contract` fails | `data/train.csv` breaks `data/schema.json`: a column, a type, a range, duplicates, missing values, or the churn share | The message names the rule. Fix the data, or change the schema in the same reviewed pull request |
| `Train, evaluate, gate` fails; the summary reads `Model gate: BLOCKED` | The model is under a floor, or worse than `metrics/baseline.json` | By design. Read the table in the summary. Change the model or the features. Lower a floor only in a reviewed change to `metrics/thresholds.json` |
| A workflow's Google sign-in step is refused | The run is not from this repository's `main` (applies and deployments trust `main` only), or the variables point to another project | Run from `main`; compare `gh variable list` with the outputs of §7.1 and §8 |
| `Deploy model service` cannot push the image or deploy | The pipeline's variables (`GCP_DEPLOY_SA`, `GAR_REPOSITORY`, and the others) are missing | The second half of §8 |
| Smoke test fails | The new revision does not answer, or does not validate input | Traffic stays on the previous revision. `gcloud run services logs read churn --region="$REGION"` |
| §8's apply fails with `Service account service-…@gcp-sa-logging.iam.gserviceaccount.com does not exist` | The bootstrap was applied from a copy older than its Cloud Logging service agent | Apply the bootstrap again (§6), then re-run the failed `terraform` workflow |
| No table in BigQuery | No prediction yet, or only rejected requests (422 responses are not logged) | Make one valid prediction (§9) and wait a few minutes (about two in the real run) |

---

## 11. Tear it down

The prediction dataset is protected (`prevent_destroy`, and `delete_contents_on_destroy = false`). Destroying the stack must not delete the history it exists to keep. To delete everything this tutorial created, at once:

```bash
gcloud projects delete "$PROJECT_ID"
```

This removes the project, the log included, after a 30-day recovery window. Then `gh repo delete "$REPO"` if you no longer need the repository.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `GCP_PROJECT_ID` | Repository variable | §7.1 (bootstrap output) | Your project ID | Both workflows |
| `GCP_PROJECT_NUMBER` | Repository variable | §7.1 | The project's number | Nothing yet; kept for tools that need it |
| `GCP_REGION` | Repository variable | §7.1 | Your region | Both workflows |
| `GCP_WIF_PROVIDER` | Repository variable | §7.1 | The identity provider's full name | Both workflows' sign-in; `TF_VAR_workload_identity_provider` |
| `TF_PLAN_SA` | Repository variable | §7.1 | `tf-plan@…` | `terraform.yml`, plans |
| `TF_APPLY_SA` | Repository variable | §7.1 | `tf-apply@…` | `terraform.yml`, applies; `TF_VAR_terraform_service_account` |
| `TF_STATE_BUCKET` | Repository variable | §7.1 | Your bucket | `terraform.yml`, `init` |
| `GCP_DEPLOY_SA` | Repository variable | §8 (stack output) | `gha-deployer@…` | `ml-ci-cd.yml`, build and deploy |
| `CLOUD_RUN_RUNTIME_SA` | Repository variable | §8 | `churn-runtime@…` | `ml-ci-cd.yml`, the identity the service runs as |
| `CLOUD_RUN_SERVICE` | Repository variable | §8 | `churn` | `ml-ci-cd.yml` |
| `GAR_REPOSITORY` | Repository variable | §8 | `models` | `ml-ci-cd.yml`, the image path |
| `github_repository_id` | Terraform input | The workflow (`github.repository_id`) | The repository's ID | `infra`, the deployer's trust |
| — | Secret | — | None: OIDC, no keys | — |
