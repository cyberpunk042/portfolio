# Tutorial · MLOps · Scale-up: versioned data, a model registry, and a reviewed path from training to production

**What you will have at the end.** Two GitHub repositories:

- an **ML repository**, with the churn model, its data pointer and its pipeline;
- an **infrastructure repository**, with the Terraform code and its own workflow.

From them, in three Google Cloud projects:

- a **shared** project: the image registry, the training-data store (a DVC remote) and a private MLflow model registry, on Cloud Run with a Cloud SQL database;
- a **staging** and a **production** project, each serving the model and logging every prediction to BigQuery.

How a model reaches production:

- A pull request on the ML repository reproduces the training on the versioned data and compares the result with the production model, the **champion**, on the same held-out rows.
- A merge trains, gates and registers the model as `@challenger`. One image is built from that registered version and deployed to staging and tested, then to production after a reviewer approves. Only then does it become `@champion`.
- A merge on the infrastructure repository applies `global`, then `staging`, then `production`, again behind a reviewer.
- No Google Cloud key is stored anywhere. The only stored secrets are two GitHub App private keys (§7 explains why).

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/mlops/scaleup/README.md) and the [infrastructure README](./README.md) explain each piece and why it is there. This page gives the order to do things in, the command that produces every value, and how to check each step. Where the pipeline README's "One-time setup" lists resources to create, follow this page instead: Terraform creates them, except the first data import (§9).

**Time and cost.** About three hours the first time; the Cloud SQL instance alone takes several minutes to create. The main fixed cost is that instance (tier `db-custom-1-3840`: one virtual CPU, 3.75 GB of memory), which runs all the time. Cloud Run, storage and BigQuery cost little at this size. Check your region in the [Google Cloud pricing calculator](https://cloud.google.com/products/calculator). Section 11 removes everything.

**Who does what.** This tier assumes a team: both repositories require a reviewer who is not the author, and production requires a reviewer who did not start the run.

| Role | Needed for | Rights |
|---|---|---|
| Google Cloud administrator | §4–§6, §9.1, §11 | **Owner** of the three projects, and a billing account |
| GitHub administrator | §2, §6, §7 | **Admin** on both repositories, and the right to register GitHub Apps for the owner |
| Reviewer | §8 onward | A second person, write access to both repositories, listed in `production_reviewers` |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `gcloud`, `gh`, `terraform`, `uv`, `dvc`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns a rule from examples. MLOps: training, checking, shipping and watching models as reliably as ordinary code. |
| DVC (Data Version Control), DVC remote | A tool that versions large data files outside Git. Git keeps a small pointer file (`data/train.csv.dvc`) with the data's hash; the data itself is in a bucket, the remote. |
| MLflow, champion, challenger | An open-source model registry. Each trained model is a numbered version; the aliases `@challenger` (newly registered) and `@champion` (serving production) say which is which. |
| IAM (identity and access management), service account | Google Cloud's permissions; an identity for a program rather than a person. |
| ADC (Application Default Credentials) | Where Google's libraries, Terraform and DVC included, find your sign-in on your machine. |
| OIDC (OpenID Connect), WIF (Workload Identity Federation) | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment; WIF lets Google Cloud accept it instead of a key. |
| ID token | A short-lived token that proves who is calling. Cloud Run checks it before a request reaches MLflow. |
| GitHub App, client ID, private key | An identity you register on GitHub, with permissions you choose, installed on chosen repositories. A workflow signs with the App's private key (a `.pem` file) and gets a one-hour token. The client ID names the App. |
| Repository variable, secret, environment | `vars.NAME`, `secrets.NAME`, and a named gate with its own rules: here `staging`, `production`, `infra-global`, `infra-staging` and `infra-production`. |
| Ruleset | GitHub's rules on a branch: here, `main` accepts only reviewed pull requests whose required checks passed. |
| Terraform state, root, bootstrap | Terraform's record of what it manages, in a Cloud Storage bucket. A root is a folder planned and applied as one unit. The bootstrap is the root an administrator applies by hand. |
| JSON (JavaScript object notation), SQL (structured query language) | The text format of `gh api` and `terraform output -json`; the language you query BigQuery with. |

---

## 1. Before you start

**GitHub plan.** §2 creates **private** repositories, and the bootstrap gives the `production` environments **required reviewers**. In a private repository, required reviewers are offered only by GitHub Enterprise Cloud; on GitHub Free, Pro and Team they work in public repositories only. The other settings the bootstrap writes (environments with their branch rules, the `main` ruleset) need GitHub Team or Enterprise Cloud in a private repository. So run it either with GitHub Enterprise Cloud and private repositories, or on any organisation plan, GitHub Free included, with public repositories (`--public` instead of `--private`). Public repositories show the code to anyone. The GitHub App keys stay encrypted environment secrets: GitHub passes no secret to a workflow started from a fork, and these environments accept `main` only. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Google Cloud CLI (`gcloud`, with `bq`) | any recent | [cloud.google.com/sdk](https://cloud.google.com/sdk/docs/install) | `gcloud --version` |
| Terraform | 1.17.x (the workflows pin 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `uv` | 0.13 (the workflows pin 0.13.16) | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | `uv --version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

`uv` installs Python 3.13 and DVC for you (§9). Both repositories must belong to the **same GitHub owner**: Google Cloud trusts one owner ID.

---

## 2. Create the two repositories

**2.1 Create two private repositories, with GitHub Actions turned off** for now. The workflows need settings that do not exist yet. Replace `my-org`:

```bash
gh auth login
gh repo create my-org/churn-model --private --add-readme
gh repo create my-org/ml-infra    --private --clone
for r in my-org/churn-model my-org/ml-infra; do
  gh api -X PUT "repos/$r/actions/permissions" -F enabled=false
done
```

The ML repository gets only a README for now. Its code arrives as a pull request in §9, once there is data to train on.

**2.2 Fill the infrastructure repository**, from a read-only clone of this portfolio:

```bash
cd ml-infra && git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
cp -R ../portfolio/catalog/infrastructure/mlops/scaleup/. .
rm catalog.yaml TUTORIAL.md   # portfolio metadata; keep README.md as your documentation
```

The stack has no `# EXAMPLE` values to replace: every input comes from §3.

**2.3 Push it**, before the bootstrap. The bootstrap turns on a ruleset that, from then on, accepts changes to `main` only through reviewed pull requests:

```bash
git add -A
git commit -m "Infrastructure: bootstrap, global, staging, production"
git push -u origin main
```

---

## 3. Collect your values

```bash
cat > ~/mlops-scaleup.env <<'EOF'
export SHARED="acme-ml-shared"            # project IDs: 6–30 characters, globally unique
export STAGING="acme-ml-staging"
export PROD="acme-ml-prod"
export REGION="northamerica-northeast1"
export BILLING_ACCOUNT="000000-000000-000000"
export BUCKET="${SHARED}-tfstate"
export INFRA_REPO="my-org/ml-infra"
export ML_REPO="my-org/churn-model"
export REVIEWERS_TEAM="ml-leads"         # a team of the organisation
EOF
source ~/mlops-scaleup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Three project IDs | `shared`: state, identities, registry, DVC remote, MLflow. `staging`, `production`: one model service each | You choose them | Bootstrap input `projects`; variable `GCP_PROJECTS` (with each project's number) |
| `REGION` | Where everything regional lives | `gcloud run regions list` | Bootstrap input `region`; variable `GCP_REGION` |
| `BILLING_ACCOUNT` | Pays for the projects | `gcloud billing accounts list` | §4 only |
| `BUCKET` | Terraform's state, in the shared project | You choose it | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What Google Cloud trusts: a name can be registered again by someone else, an ID cannot | `gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap inputs `infra_repository`, `ml_repository`; variable `ML_REPOSITORY` |
| Reviewer IDs | Who approves production, infrastructure and models | Team: `gh api "orgs/${ML_REPO%%/*}/teams/$REVIEWERS_TEAM" --jq .id`. User: `gh api users/NAME --jq .id` | Bootstrap input `production_reviewers`; variable `PRODUCTION_REVIEWERS` |
| Two App client IDs and keys | §7 | GitHub, when you register the Apps | Variables `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID`; secrets `GH_PLAN_APP_KEY`, `GH_APPLY_APP_KEY` |

Everything else the workflows read is written by Terraform: by the bootstrap on the infrastructure repository, by `global` and `envs/*` on the ML repository.

**The MLflow database password** is not something you set or see. The `global` apply generates it, writes it to the database user and to Secret Manager, and keeps it out of the Terraform state (write-only arguments).

---

## 4. Create the projects and sign in

```bash
gcloud auth login
for p in "$SHARED" "$STAGING" "$PROD"; do
  gcloud projects create "$p"
  gcloud billing projects link "$p" --billing-account="$BILLING_ACCOUNT"
done
gcloud config set project "$SHARED"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com storage.googleapis.com
gcloud auth application-default login
gcloud auth application-default set-quota-project "$SHARED"
```

The bootstrap enables every other API it needs, in all three projects (`bootstrap/services.tf`).

**Check:** `gcloud projects list --filter="projectId:($SHARED $STAGING $PROD)"` lists the three.

---

## 5. Create the state bucket

```bash
gcloud storage buckets create "gs://${BUCKET}" --project="$SHARED" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
```

**Check:** `gcloud storage buckets describe "gs://${BUCKET}" --format='value(name)'` prints its name. The bootstrap adopts it and turns on versioning.

---

## 6. Apply the bootstrap

The bootstrap creates:

- the trust between GitHub and Google Cloud (the identity pool, which accepts these two repository IDs only);
- every identity: `tf-plan` (reads), one `tf-apply` per scope; for the ML repository, `ml-reader`, `ml-trainer`, `ml-builder` and one deployer per environment; the runtime identities; MLflow's;
- on the infrastructure repository: its variables, the three `infra-*` environments and the `main` ruleset.

No workflow applies it: no CI identity may change its own permissions.

**6.1 Write its inputs.** `terraform.tfvars` is git-ignored:

```bash
IDS='{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'
cat > bootstrap/terraform.tfvars <<EOF
infra_repository = $(gh api "repos/$INFRA_REPO" --jq "$IDS")
ml_repository    = $(gh api "repos/$ML_REPO" --jq "$IDS")
projects = { shared = "$SHARED", staging = "$STAGING", production = "$PROD" }
region       = "$REGION"
state_bucket = "$BUCKET"
production_reviewers = { teams = [$(gh api "orgs/${ML_REPO%%/*}/teams/$REVIEWERS_TEAM" --jq .id)] }
EOF
cat bootstrap/terraform.tfvars
```

Run it from `ml-infra`. Compare the result with [`terraform.tfvars.example`](./bootstrap/terraform.tfvars.example): the same values, with your own. The two repository lines are JSON objects, which Terraform's language also accepts. To name people instead of a team: `production_reviewers = { users = [12345, 67890] }`.

**6.2 Apply it:**

```bash
export GITHUB_TOKEN="$(gh auth token)"   # your own token: admin of the infrastructure repository
terraform -chdir=bootstrap init -backend-config="bucket=${BUCKET}"
terraform -chdir=bootstrap apply
```

Read the plan, then type `yes`.

**Check:**

```bash
gh variable list --repo "$INFRA_REPO"
```

It lists `GCP_PROJECTS`, `GCP_REGION`, `GCP_WIF_PROVIDER`, `ML_REPOSITORY`, `PRODUCTION_REVIEWERS`, `TF_PLAN_SA` and `TF_STATE_BUCKET`. Each `infra-*` environment has its own `TF_APPLY_SA`. Then `unset GITHUB_TOKEN`.

New repositories carry immutable OIDC subjects, which the bootstrap expects by default. For a repository that has not opted in, add `subject_format = "legacy"` to the file and apply again; the `subjects` output shows what each identity trusts.

---

## 7. Register the two GitHub Apps

**Why Apps, and why two.** `global` and `envs/*` manage the **ML repository's** variables, environments, reviewers and ruleset. A workflow's own token reaches only its repository; a GitHub App can reach another, and its token lasts one hour. A pull request can edit the workflow, so any key a pull-request job can reach must be read-only:

- `ml-infra-reader` serves the plans;
- `ml-infra-writer` serves applies only. Its key lives on the `infra-*` environments, which accept only `main`.

**7.1 Register each App.** Your organisation's *Settings → Developer settings → GitHub Apps → New GitHub App*:

| Field | `ml-infra-reader` | `ml-infra-writer` |
|---|---|---|
| GitHub App name | Unique on GitHub, e.g. `my-org-ml-infra-reader` | e.g. `my-org-ml-infra-writer` |
| Homepage URL | Your infrastructure repository's URL | The same |
| Webhook | Clear **Active**: the App receives no events | The same |
| Repository permissions | **Administration**, **Environments**, **Variables**: Read-only | The same three: Read and write |
| Where can this GitHub App be installed? | **Only on this account** | The same |

**7.2 Note the client ID and create a private key.** *General* shows the **Client ID** (it starts with `Iv`; it is not the App ID). *Private keys → Generate a private key* downloads a `.pem` file: GitHub keeps no copy.

**7.3 Install each App on the ML repository only**: *Install App* → your organisation → **Only select repositories** → `churn-model`.

**7.4 Hand them to the infrastructure repository:**

```bash
gh variable set GH_PLAN_APP_CLIENT_ID  --body "Iv23li…reader" --repo "$INFRA_REPO"
gh variable set GH_APPLY_APP_CLIENT_ID --body "Iv23li…writer" --repo "$INFRA_REPO"
gh secret set GH_PLAN_APP_KEY --repo "$INFRA_REPO" < ~/Downloads/my-org-ml-infra-reader.*.private-key.pem
for env in infra-global infra-staging infra-production; do
  gh secret set GH_APPLY_APP_KEY --env "$env" --repo "$INFRA_REPO" < ~/Downloads/my-org-ml-infra-writer.*.private-key.pem
done
```

**Check:** `gh secret list --repo "$INFRA_REPO"` lists `GH_PLAN_APP_KEY`; `gh secret list --env infra-production --repo "$INFRA_REPO"` lists `GH_APPLY_APP_KEY`. Then delete both `.pem` files.

**Keyless option, preview.** GitHub is previewing a way for an organisation-owned App, installable "Only on this account", to sign in from Actions with the run's OIDC token, after an organisation owner creates a federation policy for it; `actions/create-github-app-token` then needs no private key. It is in public preview, so this example still uses keys. When it is generally available, the two secrets are the only thing to remove.

---

## 8. First apply

**8.1 Turn on Actions** in the infrastructure repository only. The ML repository stays off until its code arrives in §9:

```bash
gh api -X PUT "repos/$INFRA_REPO/actions/permissions" -F enabled=true
gh workflow run terraform.yml --repo "$INFRA_REPO" --ref main
```

**8.2 Watch the chain** in *Actions → terraform*. Each root is planned, then that saved plan is applied behind its environment:

1. `global`: the registry `models`, the DVC remote bucket `<shared>-dvc`, MLflow (Cloud SQL, its artifacts bucket, the Cloud Run service). On the ML repository: its nine repository variables and its `main` ruleset.
2. `staging`: the service `churn-staging` (Google's sample image for now), its prediction log, and the ML repository's `staging` environment with its variables.
3. `production`: the same with `churn`, after a **reviewer** approves the `infra-production` job. The reviewer cannot be the person who started the run.

**Check:**

```bash
gh variable list --repo "$ML_REPO"
gh api "repos/$ML_REPO/environments" --jq '.environments[].name'
```

The first lists `DVC_REMOTE_URL`, `GAR_REPOSITORY`, `GCP_DEPLOY_SA`, `GCP_ML_READER_SA`, `GCP_ML_TRAINER_SA`, `GCP_PROJECT_ID`, `GCP_REGION`, `GCP_WIF_PROVIDER` and `MLFLOW_TRACKING_URI`; the second, `production` and `staging`. A test in the stack keeps these names equal to what the pipeline reads.

---

## 9. The first data import and the first model

**9.1 Give the data a source.** The pipeline imports its training data from a **data platform's export bucket** and re-imports from it every week. That bucket is not this stack's: it belongs to whoever produces the data. If you have none yet, create a stand-in in the shared project and put the synthetic dataset in it:

```bash
EXPORTS="${SHARED}-exports"
gcloud storage buckets create "gs://${EXPORTS}" --project="$SHARED" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
cd .. && gh repo clone "$ML_REPO" && cd churn-model
git switch -c first-model
P=../portfolio/catalog/pipelines/mlops/scaleup
cp -R "$P/." . && git checkout README.md && rm catalog.yaml
uv sync --locked --group pipeline
uv run --no-sync python scripts/make_synthetic_data.py --rows 5000 --out /tmp/train.csv
gcloud storage cp /tmp/train.csv "gs://${EXPORTS}/exports/churn/train.csv"
```

Then grant the two identities that import data read access on it. The `global` root lists exactly what to ask a data platform for:

```bash
terraform -chdir=../ml-infra/global init -backend-config="bucket=${BUCKET}" >/dev/null
terraform -chdir=../ml-infra/global output -json data_platform_grants
for sa in ml-reader ml-trainer; do
  gcloud storage buckets add-iam-policy-binding "gs://${EXPORTS}" \
    --member="serviceAccount:${sa}@${SHARED}.iam.gserviceaccount.com" --role=roles/storage.objectViewer
done
```

**9.2 Import, push and reproduce**, as the administrator, from your machine (DVC uses your ADC sign-in):

```bash
uv run --no-sync dvc remote add --local --default storage "$(gh variable get DVC_REMOTE_URL --repo "$ML_REPO")"
uv run --no-sync dvc import-url "gs://${EXPORTS}/exports/churn/train.csv" data/train.csv
uv run --no-sync dvc push
uv run --no-sync dvc repro
```

- `dvc import-url` downloads the file and writes `data/train.csv.dvc`, the pointer Git keeps, with the file's hash and its source.
- `dvc push` puts the data in the DVC remote, where CI reads it.
- `dvc repro` runs validate → train → evaluate and writes `dvc.lock`. `artifacts/metrics.json` holds the scores.

The remote's address stays a local setting (`--local`): `.dvc/config`, which is committed, does not name it.

**9.3 Open the pull request**, with Actions turned on:

```bash
gh api -X PUT "repos/$ML_REPO/actions/permissions" -F enabled=true
git add -A
git status --short     # data/train.csv itself must not be listed: DVC ignores it for Git
git commit -m "Churn model, data pointer and pipeline"
git push -u origin first-model
gh pr create --repo "$ML_REPO" --fill
```

On the pull request, `ml-ci.yml` runs the two required checks:

- `Lint & tests`;
- `Reproduce & compare with champion`: pulls the data with the read-only identity, runs `dvc repro`, shows the parameter changes, and runs the gate. There is no champion yet, so only the floors of `metrics/thresholds.json` apply.

The reviewer approves, and you merge.

**9.4 Watch the release** in *Actions → ml-train*:

1. `Train, gate, register`: trains again on `main` and registers the model in MLflow as `@challenger`, with its data pointer, `dvc.lock` and model card.
2. `Build serving image`: downloads that registered version and builds one image, pinned by digest.
3. `Staging`: deploys with no traffic, runs the smoke test, then sends it the traffic.
4. `Production`: waits for a reviewer who did not start the run, then the same.
5. `Promote to @champion`: moves the aliases. From now on, every candidate must beat this model.

**Check**, with the production address:

```bash
URL=$(gcloud run services describe churn --project="$PROD" --region="$REGION" --format='value(status.url)')
curl -s -H 'content-type: application/json' "$URL/predict" \
  -d '[{"tenure_months":3,"monthly_charges":95,"support_tickets":5,"contract":"monthly","region":"eu"}]'; echo
```

It returns a `churn_probability`. A minute later its log line is in `${PROD}.churn_predictions.run_googleapis_com_stdout` (staging's in `${STAGING}.churn_staging_predictions`; the `prediction_table` output of each `envs/*` root gives the name):

```bash
bq query --project_id="$PROD" --use_legacy_sql=false \
  "SELECT timestamp, jsonPayload.model_version, jsonPayload.churn_probability
   FROM \`${PROD}.churn_predictions.run_googleapis_com_stdout\`
   WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)"
```

**From now on:**

- Every Monday at 04:23 UTC (coordinated universal time), `ml-train` re-imports the newest export, retrains, and proposes the result. Production still waits for a reviewer.
- A change to the model or its parameters is a pull request on the ML repository; a change to the platform is a pull request on the infrastructure repository.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| `Reproduce & compare with champion` cannot pull the data | `dvc push` was not run, or the data pointer names a file the remote does not have | §9.2, then push the branch again |
| Scheduled `ml-train` fails at **Refresh training data** | The identities cannot read the export bucket | The grants of §9.1 (`data_platform_grants`) |
| The gate fails | The model is under a floor, or worse than the champion on the same rows | By design: the run summary shows the table. Change the model, or lower a floor in a reviewed change to `metrics/thresholds.json` |
| A Google sign-in step is refused | The job is not where its identity is bound: the trainer and builder trust `main` only, each deployer its environment, each `tf-apply` its `infra-*` environment | Run from `main`; the bootstrap's `subjects` output shows each exact subject |
| A call to MLflow is refused | The caller is not `ml-reader` or `ml-trainer`, or its ID token's audience is not `MLFLOW_TRACKING_URI` | Only those two identities may call MLflow, by design |
| `production` waits indefinitely | Only the person who started the run can approve, and self-review is refused | Another reviewer approves it |
| An infrastructure apply waits and then fails | The approval came after the run's saved plan expired | `gh workflow run terraform.yml --repo "$INFRA_REPO" --ref main` plans again |

---

## 11. Tear it down

Several resources protect themselves: the state bucket, the DVC remote, the MLflow artifacts bucket and both prediction datasets (`prevent_destroy`), the MLflow database and the Cloud Run services (`deletion_protection`). The data and the registry are what this tier exists to keep, so the stack has no destroy path. To delete everything:

1. Turn off the database's own deletion protection, which Cloud SQL enforces apart from Terraform:

   ```bash
   gcloud sql instances patch mlflow --project="$SHARED" --no-deletion-protection
   ```

2. Delete the three projects. Everything in them goes, after a 30-day recovery window:

   ```bash
   for p in "$PROD" "$STAGING" "$SHARED"; do gcloud projects delete "$p"; done
   ```

3. Delete the two GitHub Apps (*Settings → Developer settings → GitHub Apps → the App → Advanced → Delete GitHub App*), and the repositories if you no longer need them.

---

## Appendix: every variable and secret

**The infrastructure repository**

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `GCP_PROJECTS` | Repository variable | Bootstrap | JSON: `id` and `number` of each project | `_root.yml` → `TF_VAR_projects` |
| `GCP_REGION` | Repository variable | Bootstrap | Your region | `_root.yml` → `TF_VAR_region` |
| `GCP_WIF_PROVIDER` | Repository variable | Bootstrap | The identity provider's full name | Sign-in; `TF_VAR_workload_identity_provider` |
| `ML_REPOSITORY` | Repository variable | Bootstrap | JSON: owner, name and IDs of the ML repository | The App token's target; `TF_VAR_ml_repository` |
| `PRODUCTION_REVIEWERS` | Repository variable | Bootstrap | JSON: team and user IDs | `TF_VAR_production_reviewers` |
| `TF_PLAN_SA` | Repository variable | Bootstrap | `tf-plan@<shared>…` | Plans |
| `TF_STATE_BUCKET` | Repository variable | Bootstrap | Your bucket | `terraform init` |
| `TF_APPLY_SA` | Environment variable, each `infra-*` | Bootstrap | `tf-apply-<scope>@…` | Applies |
| `GH_PLAN_APP_CLIENT_ID` | Repository variable | You, §7.4 | `ml-infra-reader`'s client ID | Plans |
| `GH_APPLY_APP_CLIENT_ID` | Repository variable | You, §7.4 | `ml-infra-writer`'s client ID | Applies |
| `GH_PLAN_APP_KEY` | Repository secret | You, §7.4 | `ml-infra-reader`'s private key | Plans |
| `GH_APPLY_APP_KEY` | Environment secret, each `infra-*` | You, §7.4 | `ml-infra-writer`'s private key | Applies |

**The ML repository**

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `GCP_WIF_PROVIDER` | Repository variable | `global` | The identity provider | Every sign-in |
| `GCP_ML_READER_SA` | Repository variable | `global` | `ml-reader@…` | `reproduce`, `build` |
| `GCP_ML_TRAINER_SA` | Repository variable | `global` | `ml-trainer@…` | `train`, `promote` |
| `GCP_DEPLOY_SA` | Repository variable, overridden per environment | `global` (the builder); `envs/*` (each deployer) | `ml-builder@…`; `deploy-<env>@…` | `build`; `_deploy.yml` |
| `MLFLOW_TRACKING_URI` | Repository variable | `global` | MLflow's address, also the ID-token audience | Every ML job |
| `DVC_REMOTE_URL` | Repository variable | `global` | `gs://<shared>-dvc/churn` | `reproduce`, `train` |
| `GCP_PROJECT_ID`, `GAR_REPOSITORY` | Repository variables | `global` | The shared project; `models` | `build` |
| `GCP_REGION` | Repository variable, and per environment | `global`; `envs/*` | Your region | `build`, `_deploy.yml` |
| `CLOUD_RUN_SERVICE` | Environment variable | `envs/*` | `churn-staging`; `churn` | `_deploy.yml` |
| `CLOUD_RUN_RUNTIME_SA` | Environment variable | `envs/*` | `churn-staging@…`; `churn-production@…` | `_deploy.yml` |
| — | Secret | — | None: OIDC and ID tokens, no keys | — |
