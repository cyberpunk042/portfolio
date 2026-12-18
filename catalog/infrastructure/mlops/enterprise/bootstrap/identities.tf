# -----------------------------------------------------------------------------
# Every service account of the stack, every trust GitHub has in one of them,
# and every project-level grant, all here, applied by an administrator. The
# Terraform identities that CI uses can create resources and grant access to
# them one resource at a time. None can create an identity, change a trust,
# grant a project-level role or use a key.
#
# The account IDs are a contract: the other roots rebuild these emails from
# the project IDs (their locals.tf), so a plan sees the same values as an
# apply without reading this root's state.
# -----------------------------------------------------------------------------

# ---- Terraform ------------------------------------------------------------

resource "google_service_account" "tf_plan" {
  project      = var.projects.security
  account_id   = "tf-plan"
  display_name = "Terraform plan (${var.infra_repository.name}, any branch, read-only)"
}

resource "google_service_account" "tf_apply" {
  for_each = local.scopes

  project      = var.projects.security
  account_id   = "tf-apply-${each.key}"
  display_name = "Terraform apply of ${each.key} (${var.infra_repository.name}, environment infra-${each.key})"
}

# Plans run on pull requests and in the merge queue, from any ref of this
# repository.
resource "google_service_account_iam_member" "tf_plan_wif" {
  service_account_id = google_service_account.tf_plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.principal.infra_any_ref
}

# An apply identity only from a job in its GitHub environment: main only,
# and a change approver for production scopes (github.tf).
resource "google_service_account_iam_member" "tf_apply_wif" {
  for_each = local.scopes

  service_account_id = google_service_account.tf_apply[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.principal.infra_apply[each.key]
}

# Read-only everywhere: resources and IAM policies (a plan compares them).
# In the clusters, container.viewer reads every Kubernetes object except
# Secrets; the runner and platform roots add a Role that lets it read the
# Helm release records, and nothing else that is secret (README §4).
locals {
  plan_roles = merge(
    { for pair in setproduct(keys(var.projects), ["roles/viewer", "roles/iam.securityReviewer"]) : "${pair[0]}/${pair[1]}" => { project = pair[0], role = pair[1] } },
    { for c in local.clusters : "${c}/roles/container.viewer" => { project = c, role = "roles/container.viewer" } },
  )
}

resource "google_project_iam_member" "tf_plan" {
  for_each = local.plan_roles

  project = var.projects[each.value.project]
  role    = each.value.role
  member  = google_service_account.tf_plan.member
}

# Reading state needs no key permission: Cloud Storage decrypts with its own
# agent. Plans run with -lock=false: this identity cannot write a lock.
resource "google_storage_bucket_iam_member" "tf_plan_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.tf_plan.member
}

# What each scope creates, in its own project, and nothing else.
#   ml        registry, buckets, Cloud SQL, Cloud Run, the VPC MLflow
#             reaches its database through (and the IAM of all of these)
#   training  the cluster, its VPC and NAT, the runner App's secrets,
#   serving   and everything inside the cluster (container.admin)
locals {
  apply_roles = {
    ml = [
      "roles/artifactregistry.admin",
      "roles/cloudsql.admin",
      "roles/compute.networkAdmin",
      "roles/run.admin",
      "roles/servicenetworking.networksAdmin",
      "roles/storage.admin",
    ]
    training = local.cluster_apply_roles
    serving  = local.cluster_apply_roles
  }

  cluster_apply_roles = [
    "roles/compute.networkAdmin",
    "roles/container.admin",
    "roles/secretmanager.admin",
  ]
}

resource "google_project_iam_member" "tf_apply" {
  for_each = merge([
    for scope, roles in local.apply_roles : {
      for role in roles : "${scope}/${role}" => { scope = scope, role = role }
    }
  ]...)

  project = var.projects[each.value.scope]
  role    = each.value.role
  member  = google_service_account.tf_apply[each.value.scope].member
}

# Each apply identity reads every state (a root reads another's outputs
# through its own variables, not remote state, but a reviewer may compare)
# and writes only its own scope's prefix, where its roots' states and lock
# files live.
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
#   ml-reader   any branch: pull requests, build, drift. Reads data, calls MLflow
#   ml-trainer  main: training, approvals, promotion. Adds data, calls MLflow
#   ml-builder  main: pushes serving images (GCP_DEPLOY_SA of the pipeline)
#
# Deployment itself is a GitOps commit (a GitHub App token, not a cloud
# identity): no ML repository identity can reach a cluster.

resource "google_service_account" "ml" {
  for_each = {
    reader  = "Reads the DVC remote and calls MLflow (${var.ml_repository.name}, any branch)"
    trainer = "Adds to the DVC remote and calls MLflow (${var.ml_repository.name}, main)"
    builder = "Pushes serving images (${var.ml_repository.name}, main)"
  }

  project      = var.projects.ml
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

# ---- Runtime identities ----------------------------------------------------

resource "google_service_account" "mlflow" {
  project      = var.projects.ml
  account_id   = "mlflow-server"
  display_name = "MLflow tracking server and registry runtime"
}

# MLflow logs in to PostgreSQL as itself (IAM database authentication):
# cloudsql.client to open a connection through the Auth Proxy, instanceUser
# to log in. No database password exists in this tier.
resource "google_project_iam_member" "mlflow_sql" {
  for_each = toset(["roles/cloudsql.client", "roles/cloudsql.instanceUser"])

  project = var.projects.ml
  role    = each.value
  member  = google_service_account.mlflow.member
}

# The nodes of each cluster run as a dedicated account with Google's
# least-privilege node role (logs, metrics), never as the Compute Engine
# default account, which has Editor on the project. Pods do not run as it:
# with Workload Identity Federation for GKE, the metadata server gives each
# pod its Kubernetes service account's identity.
resource "google_service_account" "nodes" {
  for_each = local.clusters

  project      = var.projects[each.key]
  account_id   = "gke-nodes"
  display_name = "Nodes of the ${each.key} cluster"
}

resource "google_project_iam_member" "nodes" {
  for_each = local.clusters

  project = var.projects[each.key]
  role    = "roles/container.defaultNodeServiceAccount"
  member  = google_service_account.nodes[each.key].member
}

# actAs, on exactly one account each: whoever creates a service or a node
# pool that runs as an identity must be allowed to act as it.
resource "google_service_account_iam_member" "act_as" {
  for_each = merge(
    { "mlflow/tf-apply-ml" = { account = google_service_account.mlflow.name, member = google_service_account.tf_apply["ml"].member } },
    { for c in local.clusters : "gke-nodes-${c}/tf-apply-${c}" => { account = google_service_account.nodes[c].name, member = google_service_account.tf_apply[c].member } },
  )

  service_account_id = each.value.account
  role               = "roles/iam.serviceAccountUser"
  member             = each.value.member
}
