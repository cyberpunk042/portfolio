# MLOps · Scale-up — a model registry, versioned data and two serving environments, as code

**What this is.** The Terraform code, in its own repository, for the [MLOps · Scale-up pipeline](../../../pipelines/mlops/scaleup/README.md) on Google Cloud. It creates:

- a shared project with the image registry, the versioned training-data store, and an MLflow model registry with its database;
- a staging project and a production project, each serving the model and logging its predictions;
- every identity the ML pipeline uses;
- the GitHub environments, reviewers and rules that gate it.

**The problem it solves.** The pipeline needs a dozen pieces set up consistently. A pull request must be able to read the data store but not change it. Only CI may reach the model registry. Staging and production must be separate, and each identity must do one thing. Built by hand, the permissions grow too wide and the two environments drift apart. A model registry also holds the record of every model ever shipped, so its database password, backups and deletion protection matter.

**How it works**, in four steps:

1. **An administrator applies the bootstrap.** Everything that decides who may do what lives here and nowhere else: every service account, every trust between GitHub and Google, every project-level permission. The identities Terraform's own pipeline uses can create resources and grant access to *those* resources, but none of them can change who administers a project.
2. **The shared resources apply first.**
   - The image registry, with a cache of the images it pulls from GHCR.
   - The data store, where training can add a data version but never delete or overwrite one.
   - MLflow on Cloud Run, reachable only with a Google-signed token. Its PostgreSQL database password never appears in a plan or in the state.
3. **Staging, then production, from one module.** Both call the same code and differ only in their arguments: service name, maximum instances, and reviewers. Production waits for a reviewer other than the author.
4. **Each identity does one thing.** Pull requests read the data and the registry; `main` trains and builds; one deployer per environment may deploy that one service only, and only from its GitHub environment.

**What you need:** three Google Cloud projects (shared, staging, production; one project for all three also works), an administrator for the bootstrap, the ML repository, and the setup in §6. **What you get:** the whole platform of the Scale-up pipeline from reviewed code, identities that can each do only their job, a model registry that only CI can reach, and a production change to infrastructure that needs a second person.

The infrastructure behind the [MLOps · Scale-up pipeline](../../../pipelines/mlops/scaleup/README.md). It is everything that pipeline's "One-time setup" section asked you to click or script by hand, written as Terraform:
- **Google Cloud:** Workload Identity Federation and every service account, the serving-image registry, the DVC remote, MLflow (tracking server and model registry) on Cloud Run with Cloud SQL, and one Cloud Run service with a prediction log per environment.
- **GitHub:** the ML repository's variables, its `staging` and `production` environments with their reviewers, and the ruleset that makes the model gate a required check.

It lives in its **own repository**, next to the ML repository, with its own reviewers.

> **Status: statically validated.** It has been formatted and validated against the real `hashicorp/google` 8.12, `hashicorp/google-beta` 8.12, `hashicorp/random` 3.9 and `integrations/github` 6.13 schemas. It has been linted with TFLint and scanned with Trivy and Checkov. It is unit-tested with `terraform test` against mock providers: 30 tests across 4 roots and 1 module ([§10](#10-validation-and-known-limitations)). It has not been applied to a real Google Cloud organization from this repository.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what gets created, and who applies it | §2 |
| Understand each resource and why it is configured that way | §3 |
| Know what it protects against, and what risks remain | §4 |
| Lay out your repository | §5 |
| Set it up, step by step | §6 |
| Set it up in your accounts, in order, with every value and the command that gives it | [The tutorial](./TUTORIAL.md) |
| Change it, upgrade it, recover it | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| IaC (infrastructure as code), Terraform | Describing cloud resources in files that are reviewed, versioned and applied by a tool. Terraform is that tool: it compares the files with what exists and makes the difference. |
| Plan, apply | `terraform plan` shows what would change without changing anything; `terraform apply` makes the change. Here, pull requests get a plan and only `main` applies. |
| State, state bucket | Terraform's record of what it created, stored in a cloud storage bucket so every run sees the same picture. Losing it means Terraform no longer knows what it owns. |
| Root (root module) | A folder Terraform is run in, with its own state. Separate roots can be applied by different people, at different times, with different permissions. |
| Bootstrap | The root an administrator applies once by hand: it creates what CI needs before CI can run Terraform itself, such as the identities CI uses. |
| Provider, lock file | A provider is the Terraform plugin for one platform (Google Cloud, Amazon Web Services, GitHub). The lock file `.terraform.lock.hcl` records their exact versions and checksums. |
| `terraform test`, mock provider | Terraform's built-in unit tests. A mock provider answers instead of the real cloud, so the tests run without an account. |
| TFLint, Trivy | Checks run on the Terraform files: TFLint for mistakes and conventions, Trivy for insecure settings. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed; here, the workflow that plans and applies this Terraform. |
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. |
| OIDC (OpenID Connect) | The standard GitHub uses to give each run a signed, short-lived token saying which repository and branch it comes from. The cloud exchanges it for temporary credentials, so no key is stored. |
| Checkov | A second scanner for insecure settings, run next to Trivy; each catches things the other misses. |
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. |
| Project | Google Cloud's unit of resources, billing and permissions. Here: shared, staging and production. |
| Workload Identity pool and provider, service account | Google's side of OIDC, accepting tokens only from the infrastructure and ML repositories (by numeric ID); and the Google identities each job acts as (`ml-reader`, `ml-trainer`, `ml-builder`, `deploy-<env>`, …). |
| DVC (Data Version Control) bucket | The storage bucket holding every version of the training data; Git keeps only small pointer files. |
| MLflow, tracking URI (uniform resource identifier) | MLflow records training runs and holds the model registry. The tracking URI is its address, which CI also uses as the audience of its Google-signed ID token. |
| Cloud SQL, PostgreSQL, DDL (data definition language) | Google's managed database service running PostgreSQL, where MLflow keeps its records. DDL statements (which change table structure) are logged. |
| Ephemeral value, write-only argument | A Terraform value that is never stored in the plan or the state, sent through an argument the provider only writes. Used for the database password. |
| Secret Manager | Google's store for secrets; MLflow reads its database password from it. |
| SSL (Secure Sockets Layer), TLS (Transport Layer Security) | Encryption on connections; the database requires client certificates through Cloud SQL's connectors. |
| Artifact Registry, remote repository, GHCR (GitHub Container Registry) | Google's image registry. A remote repository caches images from another registry, here GHCR, where MLflow's official image lives. |
| Cloud Run, service agent | Google's service that runs containers. A service agent is the identity Google itself uses for it, for example to pull images from another project. |
| BigQuery, log sink | Each environment's predictions are copied by a log sink into a BigQuery dataset, as in [MLOps · Startup](../startup/README.md). |
| GitHub environment, ruleset | An environment (`infra-production`, `production`, …) is a gate with its own rules and reviewers; a ruleset is the set of rules on `main`. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to GitHub code scanning; Checkov's results go there. |
| IAM (Identity and Access Management) | Google Cloud's permission system: who may do what on which resource. |
| VPC (Virtual Private Cloud), private IPs (IP addresses) | A private network, and addresses reachable only inside it. The database avoids both by using Cloud SQL's connectors instead (§8). |
| Scanner rule IDs (e.g. GCP-0017, GCP-0066, GCP-0077 (Trivy rules)) | Identifiers of individual Trivy or Checkov rules. An accepted finding is recorded next to the code it concerns, with its reason. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | Several data scientists and ML engineers merging to the same model, one or two people who own the ML platform |
| Cloud | Google Cloud: one **shared** project for what every environment uses (registry, data, MLflow), one project for **staging**, one for **production** |
| Repositories | The ML repository (pipeline `ml-ci.yml`, `ml-train.yml`, `_deploy.yml`), and this one for its infrastructure |
| Wants | Every model traceable to its data and code. A registry that says which version is champion. A reviewer before a model reaches production, and before infrastructure changes do. The plan that was reviewed is the plan that runs. GitHub settings declared, not clicked |
| Does not need yet | Private networking (VPC, private IP), customer-managed encryption keys, a highly available database, policy as code, drift detection. These arrive at Enterprise |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph Infra["Infrastructure repository"]
    tfwf["terraform.yml<br/>global → staging → production"]
  end
  subgraph ML["ML repository"]
    pr["ml-ci.yml<br/>pull requests"]
    main["ml-train.yml · build<br/>main"]
    dep["_deploy.yml<br/>environment staging · production"]
  end
  subgraph Shared["Shared project"]
    wif["Workload Identity pool<br/>owner + repository IDs"]
    reader["ml-reader"]
    trainer["ml-trainer"]
    builder["ml-builder"]
    gar["Artifact Registry models<br/>immutable tags"]
    dvc["DVC bucket<br/>versioned, add-only"]
    mlflow["Cloud Run mlflow<br/>IAM invoker only"]
    sql[("Cloud SQL PostgreSQL 17<br/>connectors only")]
    art["MLflow artifacts bucket"]
  end
  subgraph Stg["Staging project"]
    d1["deploy-staging"]
    s1["Cloud Run churn-staging"]
    b1[("BigQuery<br/>churn_staging_predictions")]
  end
  subgraph Prod["Production project"]
    d2["deploy-production"]
    s2["Cloud Run churn"]
    b2[("BigQuery<br/>churn_predictions")]
  end
  pr --> wif --> reader
  main --> wif
  wif --> trainer
  wif --> builder
  dep --> wif
  wif --> d1
  wif --> d2
  reader -->|read| dvc
  trainer -->|add| dvc
  reader & trainer -->|ID token| mlflow
  mlflow --> sql
  mlflow --> art
  builder -->|push| gar
  d1 -->|deploy digest| s1
  d2 -->|deploy digest| s2
  gar -.->|pull| s1 & s2
  s1 -.->|log sink| b1
  s2 -.->|log sink| b2
  tfwf -.->|tf-apply-*| Shared & Stg & Prod
```

| Root | Applied by | Creates |
|---|---|---|
| [`bootstrap`](./bootstrap) | An administrator, by hand | APIs, the state bucket's settings, the Workload Identity pool and provider, **every** service account and trust, every project-level grant, the Cloud Run and Cloud Logging service agents, this repository's environments, variables and ruleset |
| [`global`](./global) | `tf-apply-global`, environment `infra-global` | Registry and its GHCR cache, DVC bucket, MLflow (Cloud Run, Cloud SQL, its secret and artifacts bucket), the ML repository's variables and ruleset |
| [`envs/staging`](./envs/staging) | `tf-apply-staging`, environment `infra-staging` | The staging service, its prediction log, the ML repository's `staging` environment |
| [`envs/production`](./envs/production) | `tf-apply-production`, environment `infra-production` (reviewers) | The same for production, with reviewers on the ML repository's `production` environment |

Each root keeps its state under its own prefix of the state bucket: `bootstrap/`, `global/`, `staging/`, `production/`.

---

## 3. Resource walkthrough

### 3.1 `bootstrap`: identities, trust, and what Terraform needs before it can run

The rule of this root: **anything that decides who can do what at project level is here, and nothing else is.** The CI identities can create resources, and grant access to *those resources*: a repository, a bucket, a service, a dataset, a secret. None of them holds an IAM administration role. None can create a service account, change a trust, or grant a project-level role. The [identities file](./bootstrap/identities.tf) says so in its header, and a test asserts the exact role list of every apply identity.

| Resource | File | Notes |
|---|---|---|
| State bucket (imported) | [`state.tf`](./bootstrap/state.tf) | Created once with `gcloud` (§6.1), then adopted: versioning, uniform access, public access prevention, `prevent_destroy` |
| APIs | [`services.tf`](./bootstrap/services.tf) | Per project, keyed by project ID so one project for all three still works |
| Pool and provider `github` | [`main.tf`](./bootstrap/main.tf) | Condition: `repository_owner_id` **and** `repository_id` in {infra, ML}. These are numeric, immutable IDs, so a renamed or re-created repository gets no token. `google.subject = assertion.sub`; a precondition keeps every subject this stack binds within Google's 127-byte limit |
| `tf-plan` | [`identities.tf`](./bootstrap/identities.tf) | Any branch of the infrastructure repository. `roles/viewer` and `roles/iam.securityReviewer` on each project; reads the state, cannot write the lock (plans run with `-lock=false`) |
| `tf-apply-global`, `-staging`, `-production` | [`identities.tf`](./bootstrap/identities.tf) | Each is bound to one **exact subject**: a job in the infrastructure repository's `infra-<scope>` environment. Each can write only its own state prefix. Global: `artifactregistry.admin`, `cloudsql.admin`, `run.admin`, `secretmanager.admin`, and `storage.admin` with a condition that excludes the state bucket. Staging and production: `bigquery.dataOwner`, `logging.configWriter`, `run.admin` in their own project |
| `ml-reader` | [`identities.tf`](./bootstrap/identities.tf) | Any branch of the ML repository (pull requests): reads the DVC remote, calls MLflow |
| `ml-trainer`, `ml-builder` | [`identities.tf`](./bootstrap/identities.tf) | `ref:refs/heads/main` only. A pull-request branch can never impersonate them |
| `deploy-staging`, `deploy-production` | [`identities.tf`](./bootstrap/identities.tf) | Each lives in **its environment's project** and is bound to `environment:<env>` of the ML repository. The pipeline passes no project to `gcloud`, which takes the service account's |
| `<prefix>-<env>-run`, `mlflow-server` | [`identities.tf`](./bootstrap/identities.tf) | Runtime identities. The model services read nothing (the model is in the image). MLflow gets `roles/cloudsql.client`, the only project-level grant to a runtime |
| `actAs` | [`identities.tf`](./bootstrap/identities.tf) | `serviceAccountUser` on exactly one account each: `tf-apply-global` → `mlflow-server`; `tf-apply-<env>` and `deploy-<env>` → that environment's runtime |
| Storage access records | [`audit.tf`](./bootstrap/audit.tf) | Cloud Audit Logs, Data Access (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`) for Cloud Storage in the shared project: every read and write of the state, the DVC remote and MLflow's artifacts is recorded, by identity. Google [recommends](https://cloud.google.com/storage/docs/access-logs) these over per-bucket usage logs. The resource is authoritative for Cloud Storage's audit configuration in that project: an existing one set by hand is replaced |
| Cloud Run service agents | [`agents.tf`](./bootstrap/agents.tf) | `google_project_service_identity` (google-beta). The staging and production agents must pull images from the shared registry, and Google creates an agent only on a project's first deployment. Creating them here lets `global` grant them access before any service exists |
| Cloud Logging service agents | [`agents.tf`](./bootstrap/agents.tf) | `google_workload_identity_service_agent`, one per serving project, with `roles/logging.serviceAgent`. Each prediction log sink writes as its project's Logging agent, and `serving` grants that agent access to the dataset. Google creates it lazily too, so in a new project the grant fails with "does not exist": the [MLOps · Startup real run](https://github.com/cyberpunk042/mlops-startup-demo) hit exactly that |
| GitHub | [`github.tf`](./bootstrap/github.tf) | This repository's `infra-global`, `infra-staging`, `infra-production` environments, each limited to `main`. Production has reviewers and *prevent self-review*, with no admin bypass. It also sets the variables every root reads and a ruleset requiring `terraform-ok` |

**Subjects.** GitHub's immutable format is `repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>`, the default for repositories created from 2026-07-15. The legacy `repo:OWNER/REPO:<context>` is `subject_format = "legacy"`. The [`subjects`](./bootstrap/outputs.tf) output lists every one, and the tests check both formats.

### 3.2 `global`: what every environment shares

| Resource | File | Notes |
|---|---|---|
| Artifact Registry `models` | [`registry.tf`](./global/registry.tf) | Immutable tags (`model-v<version>`, deployed by digest). Keeps the 30 most recent versions and deletes untagged images after 14 days. Writer: `ml-builder`. Reader: both deployers **and** both Cloud Run service agents, as Cloud Run requires for images from another project |
| Artifact Registry `ghcr` (remote) | [`registry.tf`](./global/registry.tf) | A pull-through cache of `ghcr.io`. MLflow's official image is pulled through it, so the service does not depend on GHCR's availability at start-up |
| DVC bucket | [`data.tf`](./global/data.tf) | Versioning, 7-day soft delete, `prevent_destroy`, public access prevention. `ml-reader`: `objectViewer`. `ml-trainer`: `objectViewer` + `objectCreator`, so it **can add a data version but never delete or overwrite one** (§8) |
| Cloud SQL `mlflow` | [`main.tf`](./global/main.tf) | PostgreSQL 17, Enterprise edition, zonal. Daily backups (14 kept) and 7 days of point-in-time recovery; deletion protection in Terraform **and** in the Cloud SQL API. A public IP with **no authorized networks**, `connector_enforcement = "REQUIRED"` and `ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"`: only a Cloud SQL connector, which checks IAM first, can open a connection. pgaudit and the connection, lock-wait, temp-file, DDL and duration logs are on |
| Database password | [`main.tf`](./global/main.tf) | An **ephemeral** `random_password`, written through the write-only `password_wo` (database user) and `secret_data_wo` (Secret Manager). It is in neither the plan nor the state. Rotate by incrementing `mlflow_db_password_version` |
| Cloud Run `mlflow` | [`main.tf`](./global/main.tf) | The digest-pinned official image (`v3.18.2-full`), command `mlflow server`. It reaches the database through Cloud Run's built-in Cloud SQL connection (a unix socket served by the Auth Proxy). Artifacts are proxied to their bucket (`MLFLOW_ARTIFACTS_DESTINATION`), so CI never needs bucket rights for models. `MLFLOW_SERVER_ALLOWED_HOSTS` is its own URL. **Invoker: `ml-reader` and `ml-trainer` only**; invoker IAM is enforced and no `allUsers` binding exists |
| MLflow URL | [`locals.tf`](./global/locals.tf) | Cloud Run's deterministic `https://mlflow-PROJECT_NUMBER.REGION.run.app`, known before the service exists. MLflow needs it at start-up, CI uses it as tracking URI **and** as ID-token audience, and a plan can compute it |
| ML repository variables and ruleset | [`github.tf`](./global/github.tf) | The nine variables of pipeline README §5.1, same names. The `main` ruleset requires a reviewed pull request (stale approvals dismissed, last push approved, threads resolved) and the checks `Lint & tests` and `Reproduce & compare with champion`, so **a challenger that loses to the champion cannot merge** |

### 3.3 `envs/<env>` and [`modules/serving`](./modules/serving)

The two roots differ only in their arguments ([staging](./envs/staging/main.tf), [production](./envs/production/main.tf)):

| Setting | Staging | Production |
|---|---|---|
| Service | `churn-staging` | `churn` |
| Max instances | 2 | 10 |
| ML repository environment | `staging`, no reviewers | `production`, `production_reviewers` (at least one, validated) with *prevent self-review* |
| Infra apply | `infra-staging` | `infra-production` (reviewers) |

The module creates the following:

| Resource | File | Notes |
|---|---|---|
| Cloud Run service | [`main.tf`](./modules/serving/main.tf) | It starts on Google's `hello` placeholder, because the pipeline's no-traffic deploy needs an existing service. Memory is 1 GiB, matching `_deploy.yml`, so an apply never shrinks a revision. Terraform owns the shape; the image, revisions and traffic belong to the pipeline (`ignore_changes`). Deletion protection is on |
| Deployer grant | [`main.tf`](./modules/serving/main.tf) | `roles/run.developer` **on this service only**, not on the project |
| Prediction log | [`logs.tf`](./modules/serving/logs.tf) | The same design as [Startup §3.3](../startup/README.md). A log sink keeps only this service's `stdout` lines whose `jsonPayload.event` is `prediction` and sends them to a dataset named after the service, in partitioned tables with a retention period. The writer identity gets `dataEditor` on that dataset only |
| GitHub environment | [`github.tf`](./modules/serving/github.tf) | Restricted to `main`; no admin bypass. Variables `CLOUD_RUN_SERVICE`, `CLOUD_RUN_RUNTIME_SA`, `GCP_REGION` and `GCP_DEPLOY_SA`. The last one **overrides** the repository-level `GCP_DEPLOY_SA` (the builder) with this environment's deployer, which is how `_deploy.yml` gets the right identity without changing a line |

---

## 4. Security model

| Concern | Control |
|---|---|
| Cloud credentials | None stored. Every job, here and in the ML repository, exchanges GitHub's OIDC token through one Workload Identity provider pinned to the owner and repository **IDs** |
| Who can be which identity | Bound by exact subject. Apply and deploy identities are bound to **one GitHub environment**; trainer and builder to `main`; plan and reader to any branch, and both are read-only for the cloud |
| Environment isolation | One project per environment. `deploy-staging` lives in the staging project and holds `run.developer` on one service, so it cannot reach production. `tf-apply-staging` has no role in the production or shared project |
| IAM administration | Only an administrator applying `bootstrap/`. CI identities hold no `resourcemanager.projectIamAdmin`, `iam.serviceAccountAdmin` or `iam.workloadIdentityPoolAdmin`; a test pins their role lists |
| State | One prefix per root. Each apply identity writes only its own prefix (an IAM condition) and the global one cannot touch the state bucket through `storage.admin` (another condition). Versioned bucket |
| Secrets in state | None. The database password is ephemeral and write-only; the GitHub App keys are GitHub secrets, never Terraform values. `no-secrets-in-state` is a design rule, and the test `database_password_never_reaches_the_state` checks it |
| MLflow | Reached only with a Google ID token for one of two identities (Cloud Run IAM). There is no MLflow password, and none to leak |
| Database | Only Cloud SQL connectors can connect. They need `roles/cloudsql.client` (held only by `mlflow-server`) and present a client certificate; no network is authorized |
| Training data | Add-only for `ml-trainer`. Versioning and soft delete protect even an administrator's mistake for 7 days |
| Who read which data, model or state | Cloud Audit Logs (Data Access) on every bucket of the shared project, with the caller's identity |
| Images | Immutable tags, deployed by digest. The same digest goes to staging, then production |
| Infrastructure changes | Pull requests plan read-only. On `main`, each root is planned again, and **that saved plan** is applied behind its `infra-<scope>` environment. Production waits for a reviewer, and Terraform refuses the plan if the state moved |
| GitHub access from CI | Two GitHub Apps: a **read-only** one for plans (a pull request can edit the workflow) and a writer whose key exists only in the `infra-*` environments |

**Known gaps, stated plainly:**
- **Cloud Run IAM is all-or-nothing** (pipeline README §4). `ml-reader`'s ID token could *write* to MLflow, for example create runs. It cannot touch the DVC remote's history, push an image or deploy.
- **The database has a public IP.** No network is authorized and every connection must come through an IAM-checked connector with a client certificate, but the address exists. A private IP needs a VPC with private services access, which nothing else in this tier needs; that is the Enterprise tier's.
- **Google-managed encryption keys** throughout. Access is decided by IAM, not by the key; customer-managed keys come with Enterprise.

---

## 5. Repository contract

**This repository.** `bootstrap/` sets every variable the workflow reads, except the GitHub Apps' credentials (§6.2):

| Variable | Scope | Read as |
|---|---|---|
| `GCP_REGION`, `GCP_WIF_PROVIDER`, `GCP_PROJECTS` (JSON: `id` and `number` per project), `TF_STATE_BUCKET`, `TF_PLAN_SA`, `ML_REPOSITORY` (JSON), `PRODUCTION_REVIEWERS` (JSON) | Repository | `TF_VAR_region`, `TF_VAR_workload_identity_provider`, `TF_VAR_projects`, backend bucket, plan identity, `TF_VAR_ml_repository`, `TF_VAR_production_reviewers` |
| `TF_APPLY_SA` | Each `infra-<scope>` environment | The apply identity of that scope |
| `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID` | Repository | GitHub App client IDs (you set them) |
| Secret `GH_PLAN_APP_KEY` | Repository | Read-only App's key |
| Secret `GH_APPLY_APP_KEY` | Each `infra-*` environment | Writer App's key |

**The ML repository.** The stack sets every variable the pipeline reads (pipeline README §5.1 and §5.2), and the tests assert the names:

| Set by | Variables |
|---|---|
| `global` (repository) | `GCP_WIF_PROVIDER`, `GCP_ML_READER_SA`, `GCP_ML_TRAINER_SA`, `GCP_DEPLOY_SA` (builder), `MLFLOW_TRACKING_URI`, `DVC_REMOTE_URL`, `GCP_PROJECT_ID`, `GCP_REGION`, `GAR_REPOSITORY` |
| `envs/<env>` (environment) | `CLOUD_RUN_SERVICE`, `CLOUD_RUN_RUNTIME_SA`, `GCP_DEPLOY_SA` (that environment's deployer), `GCP_REGION` |

**Naming contract.** `global/` and `envs/` rebuild service-account emails from project IDs instead of reading `bootstrap/`'s state, so a pull-request plan sees the same values as an apply. Renaming an account in `bootstrap/` therefore breaks the other roots, and their tests.

---

## 6. One-time setup

### 6.1 Bootstrap (an administrator, once)

You need the three projects, with billing, and an administrator who is an Owner of all three and an admin of both repositories.

```bash
SHARED=acme-ml-shared
REGION=northamerica-northeast1
BUCKET="${SHARED}-tfstate"

# The one resource Terraform cannot create for itself: where its state lives.
gcloud storage buckets create "gs://${BUCKET}" --project="$SHARED" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
```

```bash
gcloud auth application-default login
export GITHUB_TOKEN="$(gh auth token)"
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # repository IDs, projects, reviewers (git-ignored)
terraform init -backend-config="bucket=${BUCKET}"
terraform apply -var="state_bucket=${BUCKET}" -var="region=${REGION}"
```

The first apply adopts the bucket and enables the APIs. It then creates the pool, every identity and grant, and the Cloud Run and Cloud Logging service agents of staging and production, followed by this repository's environments, variables and ruleset. Repository and team IDs come from `gh api` (the commands are in [`terraform.tfvars.example`](./bootstrap/terraform.tfvars.example)). For a repository that has not opted in to immutable subjects, add `subject_format = "legacy"`.

### 6.2 Two GitHub Apps

Two Apps, because a pull request can edit the workflow, so any key a pull-request job can reach must be unable to write.

| App | Repository permissions | Installed on | Credentials |
|---|---|---|---|
| `ml-infra-reader` | Administration, Environments, Variables: **read**; Metadata: read | The ML repository | Client ID → variable `GH_PLAN_APP_CLIENT_ID`; private key → **repository** secret `GH_PLAN_APP_KEY` |
| `ml-infra-writer` | Administration, Environments, Variables: **read and write**; Metadata: read | The ML repository | Client ID → variable `GH_APPLY_APP_CLIENT_ID`; private key → secret `GH_APPLY_APP_KEY` on **each `infra-*` environment** |

### 6.3 First apply

Run **Actions → terraform → Run workflow** on `main`. The chain applies `global`, then `staging`, then `production`; production waits for its reviewer. Creating the Cloud SQL instance takes several minutes.

After this run the ML repository has its variables, environments and ruleset, and MLflow answers at `terraform output mlflow_url` (with an ID token). Two things remain outside this stack:

1. **The data platform's export bucket.** `dvc update` re-imports from it, and that bucket belongs to the data platform. Ask its owners for the grants in `terraform -chdir=global output data_platform_grants`.
2. **The first data import.** Pipeline README §6 step 5: `dvc import-url`, `dvc push`, `dvc repro`, then commit `data/train.csv.dvc` and `dvc.lock`.

---

## 7. Operating it

| Task | How |
|---|---|
| Change infrastructure | Pull request → read the three plans in the job summaries → merge → the chain plans each root again on `main` and applies that saved plan behind its environment; production waits for a reviewer |
| Rotate the database password | Increment `mlflow_db_password_version` in `global`. The apply writes a new password to the user and a new secret version, then rolls out an MLflow revision pinned to it. Requests in flight on the old revision can fail during the swap; do it outside training runs |
| Upgrade MLflow | Back up first (`gcloud sql backups create --instance=mlflow`). Change `mlflow_image` (tag **and** digest) and run MLflow's `mlflow db upgrade` against the database when the release notes say the schema changed: an administrator, through the Cloud SQL Auth Proxy |
| Change prediction retention | `prediction_retention_days` on the module. Like Startup, the dataset default applies to **new** tables only; existing tables need `bq update --time_partitioning_expiration` |
| Add a reviewer for production models | `production_reviewers` in `bootstrap/terraform.tfvars`, applied by an administrator. It flows to both GitHub environments through `PRODUCTION_REVIEWERS` |
| Clean the DVC remote (`dvc gc --cloud`) | An administrator only: `ml-trainer` cannot delete, by design |
| Upgrade a provider | Accept Dependabot's pull request, or `terraform init -upgrade` and `terraform providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64` in every root |
| An apply was not approved in time | The saved plan expires with the run; re-run the workflow on `main` and it plans again |
| Restore a bad state | `gcloud storage ls --all-versions gs://<bucket>/staging/`; copy the previous generation over the current one with the workflow stopped |
| Change an identity, a trust or a project role | A pull request to `bootstrap/`, reviewed, then applied by an administrator. CI checks and tests it but never applies it |

---

## 8. Design decisions and trade-offs

| Decision | Why | Cost |
|---|---|---|
| Every identity and project-level grant in `bootstrap/` | No CI identity can widen its own access or anyone else's; the one path to a new permission is a reviewed change applied by a person | Adding a service account is an administrator's apply, not a merge |
| One project per environment | A staging identity cannot see production by construction, not by condition. Quotas, budgets and audit logs separate cleanly | Three projects; the shared one is a dependency of both environments |
| Exact-subject bindings, not a mapped `environment` attribute | Google's documentation does not say how a mapping behaves when a claim is missing, and GitHub omits `environment` for jobs without one. `sub` is always present and states the environment | One binding per environment; long subjects are checked against the 127-byte limit |
| Deployers in their environment's project | The pipeline's `gcloud` takes the project from the service account's email, and `_deploy.yml` names no project | The registry grant must cross projects, for the deployer and the service agent |
| MLflow on Cloud Run behind IAM, not MLflow auth | No password to create, store or rotate for CI; short-lived ID tokens, audited by Cloud Run | All-or-nothing (§4): any invoker can write |
| Connector-only Cloud SQL on a public IP | Same guarantee as a private IP for who can connect (IAM, then client certificate) without a VPC, private services access and a Serverless VPC connector or Direct VPC egress | The address exists; scanners flag it (accepted inline: Trivy GCP-0017, Checkov CKV_GCP_60) |
| Ephemeral, write-only database password | It never reaches the plan or the state, so the state needs no special protection for it | Rotation is a version bump, not automatic |
| Add-only DVC remote | DVC stores data under its content hash and never needs to rewrite an object; a compromised `main` job cannot erase the lineage of a registered model | `dvc gc --cloud` is an administrator's task |
| PostgreSQL 17, not the newest major | A version Cloud SQL supports for years; upgrades are planned, not automatic | Checkov's "latest version" check is skipped inline |
| Plans with `-lock=false` | The plan identity can read the state but not write the lock object; the apply takes the lock and refuses a stale plan | Two plans can run at once, which is harmless: they write nothing |
| Google-managed keys for the registry, buckets and datasets | Access is decided by IAM; the data holds no secrets; customer-managed keys bring rotation and separation of duties that this tier has no one to own | Recorded inline for Trivy (GCP-0066) and Checkov (CKV_GCP_81, 84) |
| Cloud Audit Logs (Data Access) for the buckets, not usage-log buckets | Google's recommendation: continuous, per-identity, queryable in Cloud Logging; usage logs arrive hourly with no completeness guarantee and mainly serve public buckets, and none is public here | Data Access log volume beyond the free allotment (DVC and MLflow traffic, state reads). Checkov CKV_GCP_62 is skipped inline with this reason; Semgrep's `gcp-cloud-storage-logging` rule looks only for a usage-log bucket, so its alerts are dismissed with it |
| Two GitHub Apps, tokens not narrowed in the workflow | `actions/create-github-app-token` v3.4.0 has no input for the Variables permission; narrowing to the others would drop it. The Apps' own permissions are the control (recorded inline for zizmor) | Two Apps to create and rotate |

---

## 9. When to move to the next tier

Move to Enterprise when:

- the database or the model services must not have any public address, which means a VPC, private IP and private ingress;
- data classification requires customer-managed keys, or an auditor asks who can decrypt;
- MLflow becomes shared by several teams and needs per-model permissions rather than Cloud Run's all-or-nothing IAM;
- the registry's database must survive a zone outage (regional, highly available Cloud SQL);
- policies (allowed regions, no public IPs, labels) must be enforced on every plan, not remembered in review.

---

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (4 roots, 1 module; google 8.12.0, google-beta 8.12.0, random 3.9.1, github 6.13.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, Google ruleset 0.41.0) | No issues |
| Trivy 0.77 `config`, with the workflow's `TF_VAR_*` (`scripts/lint-iac-vars/`) | No findings. Accepted inline with reasons: GCP-0017 (database public IP, §8), GCP-0066 on three buckets (Google-managed keys), and GCP-0077 on the DVC and MLflow buckets (Data Access audit logs in place of usage logs, as Google recommends) |
| Checkov 3.4.15 | 69 passed, 0 failed, 10 skipped inline with reasons: CKV_GCP_60 and 79 (database), CKV_GCP_62 ×3 (buckets; access is recorded by Cloud Audit Logs, `bootstrap/audit.tf`), CKV_GCP_84 ×2 (registries), CKV_GCP_81 ×2 (one module skip, counted per environment), and CKV_GCP_125. CKV_GCP_125 asks for one exact `assertion.sub ==` in the provider's condition, which a pool shared by every identity of two repositories cannot have; this stack binds exact subjects per identity instead |
| `terraform test` | 30 passed: bootstrap 13, global 8, module serving 6, staging 1, production 2 |
| actionlint, zizmor | Clean; one accepted inline (`github-app`, §8) |

The tests cover:
- exact subjects in both formats, and the 127-byte limit;
- the exact role list of every apply identity, and the absence of IAM administration;
- Data Access audit logs for Cloud Storage in the shared project;
- the state conditions, per prefix and away from `storage.admin`;
- that the password is in neither the state nor the plan;
- connector-only, client-certificate-only access to the database and its logging flags;
- that MLflow's invokers are exactly reader and trainer;
- the add-only DVC grants;
- the deployer's grant on its one service;
- environment gates and reviewers;
- that the variables are exactly the pipeline's.

**Mutation tests.** Seven deliberate regressions were run against the tests, and each one failed a test:
- binding `deploy-<env>` to `main` instead of its environment;
- binding `tf-apply-<scope>` to `main` instead of its environment;
- giving the trainer `objectAdmin` on the DVC bucket;
- giving the deployer `run.admin` instead of `run.developer`;
- relaxing the database to `ENCRYPTED_ONLY`;
- turning off `log_statement`;
- a missing audit log type, tried with `DATA_READ` and `ADMIN_READ`.

The scanners also changed the design. The database now requires client certificates and logs host names, error verbosity, DDL and durations. The flags are written out one by one, so reviewers and scanners read the same thing.

**Not validated, and what to watch for on a first apply:**
- Mock providers do not evaluate IAM. The conditions on `storage.admin` and on the state prefixes are checked as expressions, not simulated. Before relying on them, check them with Policy Troubleshooter (`gcloud policy-troubleshoot iam`).
- `dvc push` with `objectViewer` + `objectCreator` has not been run here. DVC checks which objects exist before uploading and never rewrites one, so it should need nothing more. If a DVC release ever writes temporary objects and renames them, the push will fail loudly rather than overwrite.
- The MLflow image is the upstream `-full` variant (Google Cloud Storage and PostgreSQL drivers included). Nothing updates it automatically: a new version is a reviewed change of tag and digest (§7), never `latest`.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check (incl. Checkov SARIF), plan matrix on pull requests, ordered apply chain on `main`, `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root; apply the saved plan behind `infra-<scope>` |
| [`bootstrap/main.tf`](./bootstrap/main.tf) | Workload Identity pool and provider |
| [`bootstrap/identities.tf`](./bootstrap/identities.tf) | Every service account, trust and project-level grant |
| [`bootstrap/state.tf`](./bootstrap/state.tf), [`services.tf`](./bootstrap/services.tf), [`agents.tf`](./bootstrap/agents.tf), [`audit.tf`](./bootstrap/audit.tf) | State bucket (adopted), APIs, Cloud Run and Cloud Logging service agents, storage audit logs |
| [`bootstrap/github.tf`](./bootstrap/github.tf) | This repository's environments, variables and ruleset |
| [`global/main.tf`](./global/main.tf) | MLflow: Cloud SQL, password, secret, artifacts bucket, Cloud Run, invokers |
| [`global/registry.tf`](./global/registry.tf), [`global/data.tf`](./global/data.tf) | Serving-image registry and GHCR cache; DVC remote |
| [`global/github.tf`](./global/github.tf) | The ML repository's variables and `main` ruleset |
| [`envs/staging/main.tf`](./envs/staging/main.tf), [`envs/production/main.tf`](./envs/production/main.tf) | What differs between environments |
| [`modules/serving`](./modules/serving/main.tf) | One environment: service, deployer grant, prediction log, GitHub environment |

### Sources

The design follows current Google Cloud, GitHub, Terraform and MLflow documentation:
- [Workload Identity Federation with deployment pipelines](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)
- [GitHub: OpenID Connect reference](https://docs.github.com/en/actions/reference/security/oidc), for the subject formats
- [Connect from Cloud Run to Cloud SQL for PostgreSQL](https://cloud.google.com/sql/docs/postgres/connect-run)
- [Cloud SQL Language Connectors](https://cloud.google.com/sql/docs/postgres/connect-connectors)
- [Configure SSL/TLS on Cloud SQL](https://cloud.google.com/sql/docs/postgres/configure-ssl-instance): connectors verify client and server identity whatever the SSL mode
- [Cloud Run access control](https://cloud.google.com/run/docs/securing/managing-access)
- [Deploying container images to Cloud Run](https://cloud.google.com/run/docs/deploying), including images from other projects
- [Artifact Registry remote repositories](https://cloud.google.com/artifact-registry/docs/repositories/remote-overview)
- [Routing logs to BigQuery](https://cloud.google.com/logging/docs/export/bigquery)
- [Cloud Storage usage logs and storage logs](https://cloud.google.com/storage/docs/access-logs): "In most cases, Cloud Audit Logs is the recommended method"
- [Terraform write-only arguments](https://developer.hashicorp.com/terraform/language/manage-sensitive-data/write-only)
- [MLflow's official images](https://github.com/mlflow/mlflow/pkgs/container/mlflow)
