# -----------------------------------------------------------------------------
# Every service account of the stack, every trust GitHub has in one of them,
# and every project-level grant, all here, applied by an administrator. The
# Terraform identities that CI uses can create resources and grant access to
# them, one resource at a time, but they cannot create an identity, change a
# trust or grant a project-level role: none of them holds IAM administration.
#
# The account IDs are a contract: global/ and envs/ rebuild these emails from
# the project IDs (their locals.tf), so a plan sees the same values as an
# apply without reading this root's state.
# -----------------------------------------------------------------------------

# ---- Terraform ------------------------------------------------------------

resource "google_service_account" "tf_plan" {
  project      = var.projects.shared
  account_id   = "tf-plan"
  display_name = "Terraform plan (${var.infra_repository.name}, any branch, read-only)"
}

resource "google_service_account" "tf_apply" {
  for_each = local.scopes

  project      = var.projects.shared
  account_id   = "tf-apply-${each.key}"
  display_name = "Terraform apply of ${each.key} (${var.infra_repository.name}, environment infra-${each.key})"
}

# Plans run on pull requests, from any branch of this repository.
resource "google_service_account_iam_member" "tf_plan_wif" {
  service_account_id = google_service_account.tf_plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.principal.infra_any_ref
}

# An apply identity only from a job in its GitHub environment: main only,
# and a reviewer for production (github.tf).
resource "google_service_account_iam_member" "tf_apply_wif" {
  for_each = local.scopes

  service_account_id = google_service_account.tf_apply[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.principal.infra_apply[each.key]
}

# Read-only everywhere: resources, IAM policies (a plan compares them) and
# every state. Plans run with -lock=false: this identity cannot write a lock.
resource "google_project_iam_member" "tf_plan" {
  # Keyed by project ID: with one project for all three, one grant each.
  for_each = {
    for pair in setproduct(distinct(values(local.project_ids)), ["roles/viewer", "roles/iam.securityReviewer"]) :
    "${pair[0]}/${pair[1]}" => { project = pair[0], role = pair[1] }
  }

  project = each.value.project
  role    = each.value.role
  member  = google_service_account.tf_plan.member
}

resource "google_storage_bucket_iam_member" "tf_plan_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.tf_plan.member
}

# What each scope creates, in its own project, and nothing else.
#   global       registry (and its IAM), Cloud SQL, Cloud Run, Secret
#                Manager, buckets (and their IAM)
#   staging,     the model service (and its IAM), the prediction dataset
#   production   (and its IAM), the log sink
locals {
  apply_roles = {
    global = [
      "roles/artifactregistry.admin",
      "roles/cloudsql.admin",
      "roles/run.admin",
      "roles/secretmanager.admin",
    ]
    staging    = local.serving_apply_roles
    production = local.serving_apply_roles
  }

  serving_apply_roles = [
    "roles/bigquery.dataOwner",
    "roles/logging.configWriter",
    "roles/run.admin",
  ]
}

resource "google_project_iam_member" "tf_apply" {
  for_each = merge([
    for scope, roles in local.apply_roles : {
      for role in roles : "${scope}/${role}" => { scope = scope, role = role }
    }
  ]...)

  project = local.project_ids[local.scope_project[each.value.scope]]
  role    = each.value.role
  member  = google_service_account.tf_apply[each.value.scope].member
}

# global/ creates two buckets and sets their IAM, which takes storage.admin
# in the shared project, where the state bucket also lives. The condition
# keeps the state bucket and its objects out of reach; the grants below are
# the only way to it.
resource "google_project_iam_member" "tf_apply_global_storage" {
  project = var.projects.shared
  role    = "roles/storage.admin"
  member  = google_service_account.tf_apply["global"].member

  condition {
    title       = "not-the-state-bucket"
    description = "Every bucket of the project except ${var.state_bucket}."
    expression  = "!(resource.name == '${local.state_bucket_resource}' || resource.name.startsWith('${local.state_bucket_resource}/'))"
  }
}

# Each apply identity reads every state (a root may need another's outputs
# one day; no secret is in any of them) and writes only its own prefix,
# which is also where its lock file lives.
resource "google_storage_bucket_iam_member" "tf_apply_state_read" {
  for_each = local.scopes

  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.tf_apply[each.key].member
}

resource "google_storage_bucket_iam_member" "tf_apply_state_write" {
  for_each = local.scopes

  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectUser"
  member = google_service_account.tf_apply[each.key].member

  condition {
    title       = "own-state-prefix"
    description = "Objects under ${each.key}/ only."
    expression  = "resource.name.startsWith('${local.state_bucket_resource}/objects/${each.key}/')"
  }
}

# ---- The ML repository's identities ----------------------------------------
#
#   ml-reader      any branch (pull requests): read the DVC remote, call MLflow
#   ml-trainer     main: write the DVC remote, call MLflow
#   ml-builder     main: push serving images
#   deploy-<env>   environment <env> of the ML repository: deploy that
#                  environment's service. Lives in that environment's project,
#                  because the pipeline names no project: gcloud takes the
#                  service account's.

resource "google_service_account" "ml" {
  for_each = {
    reader  = "Reads the DVC remote and calls MLflow (${var.ml_repository.name}, any branch)"
    trainer = "Writes the DVC remote and calls MLflow (${var.ml_repository.name}, main)"
    builder = "Pushes serving images (${var.ml_repository.name}, main)"
  }

  project      = var.projects.shared
  account_id   = "ml-${each.key}"
  display_name = each.value
}

resource "google_service_account_iam_member" "ml_wif" {
  for_each = {
    reader  = local.principal.ml_any_ref
    trainer = local.principal.ml_main
    builder = local.principal.ml_main
  }

  service_account_id = google_service_account.ml[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = each.value
}

resource "google_service_account" "deploy" {
  for_each = local.environments

  project      = local.project_ids[each.key]
  account_id   = "deploy-${each.key}"
  display_name = "Deploys the ${each.key} model service (${var.ml_repository.name}, environment ${each.key})"
}

resource "google_service_account_iam_member" "deploy_wif" {
  for_each = local.environments

  service_account_id = google_service_account.deploy[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.principal.ml_deploy[each.key]
}

# ---- Runtime identities ----------------------------------------------------

resource "google_service_account" "runtime" {
  for_each = local.environments

  project      = local.project_ids[each.key]
  account_id   = "${var.runtime_account_prefix}-${each.key}-run"
  display_name = "Model service runtime (${each.key}); reads nothing, the model is in the image"
}

resource "google_service_account" "mlflow" {
  project      = var.projects.shared
  account_id   = "mlflow-server"
  display_name = "MLflow tracking server and registry runtime"
}

# MLflow reaches its database through Cloud Run's Cloud SQL connection, which
# needs this project-level role. The one project-level grant to a runtime.
resource "google_project_iam_member" "mlflow_sql_client" {
  project = var.projects.shared
  role    = "roles/cloudsql.client"
  member  = google_service_account.mlflow.member
}

# actAs, on exactly one account each: whoever creates or deploys a service
# that runs as an identity must be allowed to act as it.
resource "google_service_account_iam_member" "act_as" {
  for_each = merge(
    { "mlflow/tf-apply-global" = { account = google_service_account.mlflow.name, member = google_service_account.tf_apply["global"].member } },
    { for env in local.environments : "${env}/tf-apply-${env}" => { account = google_service_account.runtime[env].name, member = google_service_account.tf_apply[env].member } },
    { for env in local.environments : "${env}/deploy-${env}" => { account = google_service_account.runtime[env].name, member = google_service_account.deploy[env].member } },
  )

  service_account_id = each.value.account
  role               = "roles/iam.serviceAccountUser"
  member             = each.value.member
}
