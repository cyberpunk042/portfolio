# MLOps · Startup: a model service, its keyless delivery and its prediction log, as code

**What this is.** The Terraform code that creates everything the [MLOps · Startup pipeline](../../../pipelines/mlops/startup/README.md) needs on Google Cloud. That is the image registry, the Cloud Run service that serves the model, the identities the pipeline uses, and the keyless trust between GitHub and Google. It also keeps a log of every prediction the model makes, for 90 days.

**The problem it solves.** The pipeline's setup section asks you to create these by hand, which cannot be reviewed or recreated. And a model in production raises a question ordinary software does not: "why did the model say that?". It comes with the first customer complaint or the first drop in a business number, and only data recorded *before* that moment can answer it. Without a prediction log from day one, nobody can tell whether the model changed or the customers did.

**How it works**, in three steps:

1. **An administrator runs the bootstrap once.** As in [DevOps · Startup](../../devops/startup/README.md), it takes over the state bucket and links GitHub runs from this repository to Google. It creates a read-only identity for pull requests, and an apply identity for `main`. At project level, the apply identity can grant one role only (`roles/run.developer`).
2. **Pull requests plan, `main` applies.** The workflow creates the image registry, the identities, and the Cloud Run service. Terraform owns the service's settings; the delivery pipeline owns which image (and so which model) runs.
3. **Every prediction is kept.** The service writes one line per prediction: the inputs, the probability and the model version. A log sink copies only those lines into a BigQuery table, split by day, and each day is deleted automatically after 90 days.

**What you need:** a Google Cloud project, an administrator for the bootstrap, and the setup in §6. **What you get:** the model's infrastructure reviewed and reproducible, no service-account key anywhere, and the history needed to answer "what did the model see, and what did it answer?", queryable with SQL.

The infrastructure behind the [MLOps · Startup pipeline](../../../pipelines/mlops/startup/README.md). Its "One-time setup" section asked you to create these by hand: the registry, the identities, Workload Identity Federation and the Cloud Run service. Here they are Terraform, plus one thing a model needs from its first day in production and a web service does not: **a record of every prediction it makes**.

One repository holds the model code, its pipeline (`ml-ci-cd.yml`) and this code (`infra/`).

> **Status: executed.** Applied to a new Google Cloud project on 2026-12-21 by following the [tutorial](./TUTORIAL.md): the bootstrap by hand, this root by its workflow through OIDC, the model deployed by its pipeline, a prediction read back from BigQuery, then a pull request planned with the read-only identity. The run, its logs and what it found are in [cyberpunk042/mlops-startup-demo](https://github.com/cyberpunk042/mlops-startup-demo). Every change is still formatted, validated against the real `hashicorp/google` 8.12 schema, linted with TFLint, scanned with Trivy and unit-tested with `terraform test` against mock providers ([§10](#10-validation-and-known-limitations)).


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what gets created, and who applies it | §2 |
| Understand each resource and why it is configured that way | §3 |
| Understand and query the prediction log | §3.3 |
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
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. |
| Workload Identity pool and provider | Google's side of OIDC: the provider accepts GitHub's tokens only from this repository, identified by its numeric ID. |
| Service account; `tf-plan`, `tf-apply`, `gha-deployer`, `churn-runtime` | Google identities for programs: Terraform plans and applies as the first two, the pipeline deploys as `gha-deployer`, the model service runs as `churn-runtime`, which has no roles. |
| Artifact Registry, Cloud Run | Google's image registry (here `models`, with immutable tags) and its service that runs containers without managing servers. |
| Prediction log | One JSON line per prediction: the inputs (features), the churn probability and the model version. No customer identifier. |
| Log sink | A Cloud Logging rule that copies matching log entries somewhere else; here, only prediction lines, into BigQuery. |
| BigQuery, partition, SQL (Structured Query Language) | BigQuery is Google's data warehouse, queried with SQL. A partitioned table is split by day, so a query on one week reads only that week, and old days can expire on their own. |
| GitHub environment, ruleset | An environment (`infrastructure`) records every apply; a ruleset is the set of rules on `main`. |
| CMEK (customer-managed encryption keys) | Encryption with keys the company controls, instead of Google-managed ones. This stack keeps Google-managed keys for the state on purpose (§8); the scanner finding that flags it is accepted inline. |
| Scanner rule IDs (e.g. GCP-0066 (a Trivy rule)) | Identifiers of individual Trivy or Checkov rules. An accepted finding is recorded next to the code it concerns, with its reason. |
| IAM (Identity and Access Management) | Google Cloud's permission system: who may do what on which resource. |
| DVC (Data Version Control) | A tool that versions training data outside Git; it arrives at the next tier. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 1–15 engineers, one or two of them doing ML alongside product work |
| Models | One model in production, trained on a CI runner in minutes |
| Cloud | One Google Cloud project per product |
| Repository | One: the model, its pipeline and its infrastructure |
| Wants | Nothing created by hand that cannot be recreated; no service-account keys; and, the day a customer or a metric asks "why did the model say that?", the data to answer |
| Does not need yet | A model registry, a staging environment, approvals for infrastructure ([Scale-up](../scaleup/README.md)) |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph GitHub["GitHub repository"]
    pipe["ml-ci-cd.yml<br/>(train · gate · deploy)"]
    tf["terraform.yml<br/>(infrastructure)"]
  end
  subgraph GCP["Google Cloud project"]
    wif["Workload Identity pool<br/>bound to repository ID"]
    plan["tf-plan<br/>read-only"]
    apply["tf-apply<br/>main only"]
    dep["gha-deployer<br/>main only"]
    ar["Artifact Registry<br/>models (immutable tags)"]
    run["Cloud Run<br/>churn"]
    rt["churn-runtime<br/>(no roles)"]
    sink["Log sink<br/>prediction lines only"]
    bq["BigQuery<br/>churn_predictions<br/>partitioned · 90 days"]
    gcs["State bucket<br/>(versioned)"]
  end
  tf -- "pull request" --> wif --> plan
  tf -- "main" --> wif --> apply
  pipe -- "main" --> wif --> dep
  dep -- "push image<br/>(model inside)" --> ar
  dep -- "new revision" --> run
  run -- "runs as" --> rt
  run -- "one JSON line<br/>per prediction" --> sink --> bq
  plan -. read .-> gcs
  apply -- "read / write" --> gcs
```

| Root | Applied by | Resources |
|---|---|---|
| `infra/bootstrap` | An administrator, once | APIs, state bucket (adopted), Cloud Logging service agent, Workload Identity pool and provider, `tf-plan`, `tf-apply` and their bindings |
| `infra` | The `terraform` workflow, on `main` | Artifact Registry `models`, `gha-deployer`, `churn-runtime`, Cloud Run service `churn`, public invoker binding, prediction dataset, log sink and its grant |

## 3. Resource walkthrough

### 3.1 `infra/bootstrap`: what Terraform needs before it can run

This root is the one of [DevOps · Startup](../../devops/startup/README.md#31-infrabootstrap-what-terraform-needs-before-it-can-run), with three more APIs (BigQuery, Logging, Workload Identity), the Cloud Logging service agent, and two more roles for `tf-apply`.

**State bucket** ([`state.tf`](./infra/bootstrap/state.tf)).
- Created once with `gcloud`, because it must exist before `terraform init`. An `import` block adopts it on the first apply.
- Versioned, with uniform access and enforced public-access prevention. `deletion_policy = "PREVENT"` and `prevent_destroy` mean neither Google nor Terraform will delete it.

**Access records** ([`audit.tf`](./infra/bootstrap/audit.tf)). Cloud Audit Logs, Data Access (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`) for Cloud Storage in this project: every read and write of the state is recorded, by identity. Google [recommends](https://cloud.google.com/storage/docs/access-logs) these over per-bucket usage logs, which arrive hourly with no completeness guarantee and mainly serve buckets open to `allUsers`. It changes the project's IAM policy, so it lives in bootstrap. The resource is authoritative for Cloud Storage's audit configuration in the project: an existing one set by hand is replaced.

**Cloud Logging service agent** ([`agents.tf`](./infra/bootstrap/agents.tf)). The log sink writes into BigQuery as Cloud Logging's service agent, and `infra` grants that agent access to the dataset. Google creates most service agents only when a service first needs one, and [you can't grant roles to service agents that don't exist yet](https://cloud.google.com/iam/docs/create-service-agents). In a new project the grant fails with `Service account service-…@gcp-sa-logging.iam.gserviceaccount.com does not exist`: the real run hit exactly that. The bootstrap therefore creates the agent (`google_workload_identity_service_agent`, which needs the Workload Identity API) and gives it its usual role, `roles/logging.serviceAgent`, before `infra` ever runs.

**Workload Identity pool and provider** ([`main.tf`](./infra/bootstrap/main.tf)).
- The provider accepts only tokens whose `repository_owner_id` and `repository_id` are this repository's **numeric IDs**. That holds for both the legacy and the [immutable](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims) `sub` formats, and it survives a rename.
- The mapping builds `attribute.repository_ref = repository_id@ref`. One principal set can therefore mean "this repository **and** the `main` branch".

**Terraform's two identities.**

| Identity | Impersonable from | Can do |
|---|---|---|
| `tf-plan` | Any ref of the repository (pull requests) | `roles/viewer`, `roles/iam.securityReviewer` (a plan must read IAM policies), read the state objects |
| `tf-apply` | `refs/heads/main` only | The admin roles for what `infra/` creates, write the state, and `projectIamAdmin` **with a condition** |

`tf-apply`'s roles, each for something `infra/` creates:

| Role | For | Checked against |
|---|---|---|
| `roles/artifactregistry.admin` | The `models` repository and its IAM | |
| `roles/bigquery.dataOwner` | Creating the prediction dataset (`bigquery.datasets.create`) and granting the sink on it (`bigquery.datasets.setIamPolicy`) | [BigQuery roles reference](https://cloud.google.com/iam/docs/roles-permissions/bigquery). `dataEditor` can create a dataset but not set its IAM |
| `roles/logging.configWriter` | The log sink (`logging.sinks.create`, `update`, `delete`) | [Logging roles reference](https://cloud.google.com/iam/docs/roles-permissions/logging) |
| `roles/iam.serviceAccountAdmin` | The two service accounts and their IAM | |
| `roles/run.admin` | The service and its invoker binding | |
| `roles/serviceusage.serviceUsageAdmin` | APIs | |

`projectIamAdmin` is limited by an IAM condition Google evaluates on every `setIamPolicy` call:

```text
api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(["roles/run.developer"])
```

`tf-apply` can grant or revoke `roles/run.developer` at project level and nothing else. Every other grant in `infra/` is on a single resource: a repository, a service account, a dataset.

### 3.2 `infra`: what the pipeline deploys to

**Artifact Registry `models`** ([`registry.tf`](./infra/registry.tf)).
- Each image carries its model (pipeline README §3.4), so an image digest identifies code, dependencies **and** model.
- **Immutable tags.** The pipeline tags images with the commit SHA and deploys by digest, so a tag never moves.
- **Cleanup policies.** The 30 most recent images are kept for rollbacks; untagged images go after 14 days, the rest after 90.

**Identities** ([`iam.tf`](./infra/iam.tf)).

| Service account | Role | Scope |
|---|---|---|
| `churn-runtime` | none | What the service runs as. The model is in the image, so the service reads nothing from the project |
| `gha-deployer` | `roles/run.developer` | Project (Google has no narrower scope for deploying revisions) |
| | `roles/artifactregistry.writer` | The `models` repository only |
| | `roles/iam.serviceAccountUser` | `churn-runtime` only (to deploy revisions that run as it) |
| | `roles/iam.workloadIdentityUser` | `refs/heads/main` of this repository only |

**Cloud Run service `churn`** ([`main.tf`](./infra/main.tf)).

| Owned by Terraform | Owned by the pipeline |
|---|---|
| Name, region, ingress, runtime identity | The container image, and so the model |
| Scaling (0 to `max_instances`, a cost ceiling) | Revisions and their names |
| CPU, **1 GiB memory** (the pipeline's `--memory=1Gi`), concurrency, timeout | Traffic split and the `candidate` tag |
| Deletion protection | Labels the deploy action adds |

`lifecycle.ignore_changes` enforces the split; without it, every apply would roll the service back to the placeholder image. Memory is the one value both sides set, so Terraform uses the pipeline's value: an apply never shrinks a revision a model was tested on. A test asserts it.

**Public access.** The pipeline's smoke test calls the candidate revision without credentials, so `var.public = true` (the default) grants `roles/run.invoker` to `allUsers`. For an internal model, set it to `false` and give the smoke test an ID token.

### 3.3 The prediction log ([`logs.tf`](./infra/logs.tf))

The service prints one JSON line per prediction (pipeline [`serve.py`](../../../pipelines/mlops/startup/src/churn/serve.py)):

```json
{"severity": "INFO", "message": "prediction", "event": "prediction", "model_version": "3f2c…",
 "features": {"tenure_months": 5, "monthly_charges": 80.0, "support_tickets": 2, "contract": "monthly", "region": "apac"},
 "churn_probability": 0.6123}
```

Cloud Run turns a JSON line on stdout into a log entry whose `jsonPayload` is that object. Three resources take it from there:

| Resource | Setting | Why |
|---|---|---|
| `google_logging_project_sink.predictions` | `filter`: this service's revisions, the `run.googleapis.com/stdout` log, `jsonPayload.event = "prediction"` | BigQuery fixes a table's schema from the **first** entry it receives ([Cloud Logging: BigQuery schema](https://cloud.google.com/logging/docs/export/bigquery)). A start-up message or a request log reaching the table first would set the wrong schema, and later predictions would be rejected as mismatches. The service's code never changes a field's type, for the same reason |
| | `use_partitioned_tables = true` | One table, `run_googleapis_com_stdout`, partitioned by the entry's timestamp, instead of one table per day. A query filtered on `timestamp` reads only those days |
| | `unique_writer_identity = true` | The sink writes as the project's Cloud Logging service agent (`service-<project number>@gcp-sa-logging…`), which the bootstrap creates (§3.1). Google shares that agent between the project's sinks; the setting is required with `bigquery_options`, and `false` would mean the legacy `cloud-logs@system` identity ([provider docs](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/logging_project_sink#unique_writer_identity)) |
| `google_bigquery_dataset.predictions` | `default_partition_expiration_ms` = 90 days (`prediction_retention_days`) | Retention is enforced by BigQuery: the table the sink creates inherits this default, and each daily partition is dropped when it ages out. Nobody has to remember to delete anything |
| | `delete_contents_on_destroy = false`, `prevent_destroy` | Destroying the stack must not delete the history it exists to keep |
| `google_bigquery_dataset_iam_member.sink_writer` | `roles/bigquery.dataEditor` for the sink's writer identity, on this dataset | The grant is on this dataset only: through it, the sink can write here and nowhere else |

**Why from day one, at Startup size.** "What did the model see, and what did it answer?" comes up with the first complaint or the first drop in a business metric. Only data collected *before* that moment can answer it. It is also the input every later tier needs: comparing what production sees with what the model was trained on is how drift is detected. A sink and a dataset cost almost nothing until predictions arrive; adding them after the question is asked means the answer starts that day.

**What the log contains, and what it does not.** The request's features, the probability and the model version. The API has no customer identifier, so the log has none, and rejected requests (422) are not logged. If your real model's input does contain personal data, decide what to log before you copy this: the retention variable is the second control, not the first.

An example query, for the last week:

```sql
SELECT
  DATE(timestamp) AS day,
  jsonPayload.model_version AS model_version,
  COUNT(*) AS predictions,
  AVG(jsonPayload.churn_probability) AS mean_probability,
  COUNTIF(jsonPayload.features.contract = 'monthly') / COUNT(*) AS monthly_share
FROM `PROJECT_ID.churn_predictions.run_googleapis_com_stdout`
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
GROUP BY day, model_version
ORDER BY day
```

A change in `mean_probability` or `monthly_share` with the same `model_version` means the inputs changed, not the model. The `prediction_table` output gives the full table name.

## 4. Security model

| Threat | Control |
|---|---|
| A leaked long-lived key | None exists. CI exchanges a short-lived GitHub OIDC token for a short-lived Google token |
| Another repository, or a renamed or recreated one, using this trust | The provider's condition tests numeric owner and repository IDs |
| A pull request changing infrastructure before review | Pull requests can only impersonate `tf-plan` (read-only); plans run with `-lock=false` because it cannot write the lock either |
| A pull request deploying a model | `gha-deployer` is bound to `refs/heads/main` only. The pipeline's metric gate runs before any deploy |
| CI escalating its own privileges | `tf-apply` can grant `roles/run.developer` only. Bootstrap, which defines that limit, is never applied by CI |
| The prediction log growing without limit, or kept forever | Partition expiration on the dataset |
| The log sink writing elsewhere | It has its own identity, granted on one dataset |
| Losing or corrupting the state | Versioned bucket, deletion prevented in Google and in Terraform |
| Reading the state unnoticed | Cloud Audit Logs record every object read and write, with the caller's identity |
| Deleting the service or the prediction history by accident | `deletion_protection` on the service; `prevent_destroy` and no `delete_contents_on_destroy` on the dataset |

**Residual risks, stated.**
- `roles/run.developer` is project-wide in Google's model. One product per project, as here, keeps that honest.
- `roles/bigquery.dataOwner` is granted to `tf-apply` at project level, because creating a dataset is a project-level permission. It can read and change any dataset in the project. Another reason to keep one product per project.
- Anyone who can push to `main` can change infrastructure and deploy a model. The `main` ruleset (§6.4) is part of the security model.

## 5. Repository contract

```text
.
├── .github/workflows/
│   ├── ml-ci-cd.yml       # the model pipeline (from the pipeline catalogue)
│   └── terraform.yml      # this folder's workflow
├── infra/
│   ├── bootstrap/         # applied once by an administrator
│   ├── tests/             # terraform test, mock providers
│   ├── *.tf               # the model service's infrastructure
│   ├── .terraform.lock.hcl
│   └── .tflint.hcl
├── src/churn/serve.py     # prints the prediction lines this stack routes
└── …                      # data, params, scripts (the pipeline's files)
```

| Item | Expectation |
|---|---|
| `infra/.terraform.lock.hcl`, `infra/bootstrap/.terraform.lock.hcl` | Committed. CI runs `init -lockfile=readonly`, so a provider upgrade is always a reviewed change |
| `terraform.tfvars` | Never committed; local plans use a copy of [`terraform.tfvars.example`](./infra/terraform.tfvars.example) |
| The prediction line | `event = "prediction"` and stable field types. Renaming a feature or changing a type is a schema change for the BigQuery table: route it to a new table (change the dataset) rather than mixing schemas |

## 6. One-time setup

### 6.1 Bootstrap (an administrator, once)

```bash
PROJECT_ID=my-ml-project
REGION=northamerica-northeast1
BUCKET="${PROJECT_ID}-tfstate"

# The one resource Terraform cannot create for itself: where its state lives.
gcloud storage buckets create "gs://${BUCKET}" --project="$PROJECT_ID" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention

gcloud auth application-default login
cd infra/bootstrap
terraform init -backend-config="bucket=${BUCKET}"
terraform apply \
  -var="project_id=${PROJECT_ID}" -var="region=${REGION}" -var="state_bucket=${BUCKET}" \
  -var="github_repository=$(gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')"
```

### 6.2 GitHub environment and variables for Terraform

1. Create the environment **`infrastructure`**, restricted to `main`.
2. Set the repository variables the Terraform workflow reads:

```bash
terraform output -json github_variables | jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value"; done
```

### 6.3 First apply, then the pipeline's variables

Merge any change under `infra/` (or run the workflow manually on `main`). The `apply` job creates the registry, the identities, the service and the prediction log. Then set the variables the **model pipeline** reads from the stack's outputs:

```bash
terraform -chdir=infra output -json github_variables   # GCP_DEPLOY_SA, CLOUD_RUN_RUNTIME_SA, CLOUD_RUN_SERVICE, GAR_REPOSITORY, …
```

They are the names `ml-ci-cd.yml` reads (`vars.GCP_WIF_PROVIDER`, `vars.GCP_DEPLOY_SA`, …); a unit test fails if they drift. The pipeline also needs a `production` environment, which its deploy job names.

### 6.4 Ruleset on `main`

Require a pull request with one approval, the pipeline's `Lint & tests`, `Data contract` and `Train, evaluate, gate` checks, and this stack's **`Format, validate, test, lint, scan`**. Block force pushes.

## 7. Operating it

| Task | How |
|---|---|
| Change infrastructure | Pull request → read the plan in the job summary → merge → `apply` runs on `main` |
| Look at what the model answered | Query the `prediction_table` output (example in §3.3) |
| Keep predictions longer or shorter | Change `prediction_retention_days` in a pull request. A dataset's default applies to tables created **after** the change, and the sink created the table on its first entry: also set the existing table's expiration once, `bq update --time_partitioning_expiration <seconds> PROJECT_ID:churn_predictions.run_googleapis_com_stdout` |
| Change the prediction line's schema | Point the sink at a new dataset (`prediction_dataset_id`) in the same change; keep the old one until its partitions expire |
| Give the service access to something | Grant the role to `churn-runtime` on that one resource in `iam.tf` |
| Grant a new project-level role from the stack | Add it to bootstrap's `grantable_project_roles` (an administrator applies it), then use it |
| Restore a bad state | `gcloud storage ls -a gs://<bucket>/app/` lists the generations; copy the previous one back with the workflow stopped |

## 8. Design decisions and trade-offs

| Decision | Alternative | Why |
|---|---|---|
| Prediction log through a log sink | The service writes to BigQuery itself (streaming inserts or the Storage Write API) | No client library, credentials or retry logic in the model service, and no BigQuery role for `churn-runtime`. Printing a line cannot slow down or fail a prediction. The cost: delivery is Cloud Logging's, with its quotas and a short delay |
| Partitioned table | Date-sharded tables (the sink's default) | One table instead of one per day, and partition expiration enforces retention. Google's page notes that partitions reduce the bytes a query reads |
| Filter on `event = "prediction"` | Route the whole stdout log | One schema per table. Anything else on stdout would set or break it (§3.3) |
| 90-day default retention | Keep everything | Retention is a decision about data, so it is a variable with a default, not an absence. A quarter covers comparing a season with the training data |
| No customer identifier in the log | Log the full request | The API has none; adding one would turn an operations log into personal data with its own obligations |
| Bootstrap separate and manual | CI applies it | CI must not hold the power to change its own permissions |
| Re-plan and apply in one job on `main` | Apply a saved plan after an approval | One environment, and the reviewer read the PR's plan. [Scale-up](../scaleup/README.md) applies the saved plan |
| Google-managed encryption | Customer-managed keys | No key to lose or rotate at this size. The inline `#trivy:ignore:GCP-0066` on the state bucket records it; the dataset holds no identifiers |
| Cloud Audit Logs (Data Access) for the state bucket | A usage-log bucket | Google's recommendation: continuous, per-identity and queryable in Cloud Logging. The cost is Data Access log volume beyond the free allotment, here the workflow's state reads and writes. Semgrep's `gcp-cloud-storage-logging` rule looks only for a usage-log bucket, so it still flags the state bucket; that alert is dismissed with this reason |

## 9. When to move to the next tier

Move to [Scale-up](../scaleup/README.md) when:

- the data no longer fits in Git, and models need lineage to their data (DVC remote);
- "the production model" should be a registry alias, not a file in Git (MLflow);
- models need a staging environment and a human approval before production;
- several people change the infrastructure, and the plan that was reviewed must be the plan that is applied.

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (both roots, google 8.12.0, Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, Google ruleset 0.41) | No issues |
| Trivy 0.77 `config` | No findings; one accepted and justified inline (GCP-0066, state bucket CMEK) |
| `terraform test` | bootstrap 9/9, `infra` 10/10. They check the trust condition, the main-only bindings, the read-only plan identity, the IAM condition, `tf-apply`'s exact roles, state protection, Data Access audit logs for Cloud Storage, registry settings, service shape and memory, the sink's filter, destination, partitioning and identity, the dataset grant, retention and protection, and that the outputs are exactly the pipeline's variables |
| Mutation check | 8 deliberate regressions (filter without the `event` clause, date-sharded tables, the legacy writer identity, `dataOwner` for the sink, `delete_contents_on_destroy`, 512 MiB memory, `bigquery.admin` for `tf-apply`, a missing audit log type, tried with `DATA_READ` and `ADMIN_READ`): each fails a test |
| Pipeline side | The prediction line is tested in the pipeline (`test_each_prediction_is_logged_as_one_json_line`, `test_rejected_input_is_not_logged`); 13/13 tests pass |
| actionlint, zizmor | Clean |

**Run for real** (2026-12-21, [cyberpunk042/mlops-startup-demo](https://github.com/cyberpunk042/mlops-startup-demo)): the bootstrap applied by hand (28 resources, the existing state bucket imported). This root's first apply from `main` created 12 of its 13 resources, then failed on the dataset grant: the Cloud Logging service agent did not exist yet. The bootstrap now creates it (§3.1); after that, the next apply added the grant. The pipeline then deployed the model, the smoke test's prediction reached the BigQuery table about two minutes later, and a pull request's plan as `tf-plan` said `No changes`.

**Not covered by that run, and what to watch for on a first apply:**
- The table is created by the sink on the first matching entry; until a prediction is made, the dataset is empty and the query in §3.3 fails with "table not found".
- IAM propagation can take a minute. After the first deploy, check the sink in Cloud Logging's Log Router for write errors before relying on the table.
- Projects under an organisation policy restricting `allUsers` (`iam.allowedPolicyMemberDomains`) refuse the public invoker binding. Set `public = false` and authenticate the smoke test.
- Mock providers do not reproduce Google's API validation; `validate` catches schema errors, not API ones.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check, plan on pull requests, apply on `main` |
| [`infra/bootstrap/state.tf`](./infra/bootstrap/state.tf) | State bucket, adopted with an `import` block |
| [`infra/bootstrap/main.tf`](./infra/bootstrap/main.tf) | Workload Identity pool and provider, `tf-plan`, `tf-apply` |
| [`infra/bootstrap/services.tf`](./infra/bootstrap/services.tf) | Required APIs |
| [`infra/bootstrap/agents.tf`](./infra/bootstrap/agents.tf) | Cloud Logging service agent, created before `infra` grants it |
| [`infra/bootstrap/audit.tf`](./infra/bootstrap/audit.tf) | Cloud Audit Logs (Data Access) for Cloud Storage |
| [`infra/bootstrap/tests/bootstrap.tftest.hcl`](./infra/bootstrap/tests/bootstrap.tftest.hcl) | Bootstrap unit tests |
| [`infra/main.tf`](./infra/main.tf) | Cloud Run service and public invoker |
| [`infra/iam.tf`](./infra/iam.tf) | Runtime and deployer identities |
| [`infra/registry.tf`](./infra/registry.tf) | Artifact Registry with cleanup policies |
| [`infra/logs.tf`](./infra/logs.tf) | Prediction dataset, log sink and the sink's grant |
| [`infra/outputs.tf`](./infra/outputs.tf) | The pipeline's variables, the prediction table |
| [`infra/tests/app.tftest.hcl`](./infra/tests/app.tftest.hcl) | Unit tests |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint configuration |
