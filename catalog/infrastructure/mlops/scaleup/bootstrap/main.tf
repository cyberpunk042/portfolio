# -----------------------------------------------------------------------------
# Workload Identity Federation. One pool, one provider, two repositories:
# this one (Terraform) and the ML repository (the pipeline). Nothing else can
# exchange a token here.
# -----------------------------------------------------------------------------
resource "google_iam_workload_identity_pool" "github" {
  project                   = var.projects.shared
  workload_identity_pool_id = "github"
  display_name              = "GitHub Actions"
  description               = "OIDC tokens from ${var.infra_repository.name} and ${var.ml_repository.name}"

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  #checkov:skip=CKV_GCP_125:The check wants one exact `assertion.sub ==` in the condition, which a pool shared by every identity of two repositories cannot have. The condition pins the immutable owner and repository IDs, and each apply and deploy identity is bound to one exact subject (principal://.../subject/...), which is stricter.
  project                            = var.projects.shared
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub Actions"

  # Numeric IDs, not names: a freed name can be registered by someone else,
  # an ID cannot be reused.
  attribute_condition = join(" && ", [
    "assertion.repository_owner_id == '${var.infra_repository.owner_id}'",
    "assertion.repository_id in ['${var.infra_repository.id}', '${var.ml_repository.id}']",
  ])

  attribute_mapping = {
    # The exact `sub`: what the apply and deploy identities are bound to
    # (locals.tf), because only `sub` says which GitHub environment a job
    # passed. Mapping the `environment` claim itself was avoided: GitHub
    # omits it for jobs without an environment, and Google does not document
    # how a mapping on a missing claim behaves.
    "google.subject"                = "assertion.sub"
    "attribute.repository_id"       = "assertion.repository_id"
    "attribute.repository_owner_id" = "assertion.repository_owner_id"
    "attribute.ref"                 = "assertion.ref"
  }

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  lifecycle {
    precondition {
      condition     = alltrue([for sub in local.all_subjects : length(sub) <= 127])
      error_message = "A subject is longer than 127 bytes, the limit of google.subject: shorten the repository or environment names."
    }
  }
}
