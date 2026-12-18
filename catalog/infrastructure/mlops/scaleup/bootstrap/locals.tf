data "google_project" "this" {
  for_each = local.project_ids

  project_id = each.value
}

locals {
  project_ids = {
    shared     = var.projects.shared
    staging    = var.projects.staging
    production = var.projects.production
  }

  # The environments that serve a model, each in its own project.
  environments = toset(["staging", "production"])

  # One Terraform root per scope, each with its own apply identity, state
  # prefix and GitHub environment (infra-<scope>):
  #   global       registry, DVC remote, MLflow, the ML repository's settings
  #   staging      model service, prediction log, the `staging` environment
  #   production   the same, behind required reviewers
  scopes        = toset(["global", "staging", "production"])
  scope_project = { global = "shared", staging = "staging", production = "production" }

  pool = google_iam_workload_identity_pool.github.name

  # GitHub's `sub` claim (docs: "Immutable subject claims"):
  #   legacy     repo:OWNER/REPO:<context>
  #   immutable  repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>
  subject_prefix = {
    for key, repo in { infra = var.infra_repository, ml = var.ml_repository } : key => (
      var.subject_format == "immutable"
      ? "repo:${repo.owner}@${repo.owner_id}/${repo.name}@${repo.id}"
      : "repo:${repo.owner}/${repo.name}"
    )
  }

  # Exact subjects. An identity bound to a GitHub environment can only be
  # impersonated by a job that passed that environment's gate (branch policy,
  # reviewers); one bound to `main` only by a job on main.
  subjects = {
    infra_apply = { for scope in local.scopes : scope => "${local.subject_prefix.infra}:environment:infra-${scope}" }
    ml_main     = "${local.subject_prefix.ml}:ref:refs/heads/main"
    ml_deploy   = { for env in local.environments : env => "${local.subject_prefix.ml}:environment:${env}" }
  }

  # google.subject is limited to 127 bytes (Workload Identity Federation
  # attribute mapping); a longer `sub` would be rejected at token exchange.
  all_subjects = concat(
    values(local.subjects.infra_apply), [local.subjects.ml_main], values(local.subjects.ml_deploy),
  )

  principal = {
    infra_any_ref = "principalSet://iam.googleapis.com/${local.pool}/attribute.repository_id/${var.infra_repository.id}"
    ml_any_ref    = "principalSet://iam.googleapis.com/${local.pool}/attribute.repository_id/${var.ml_repository.id}"
    infra_apply   = { for scope, sub in local.subjects.infra_apply : scope => "principal://iam.googleapis.com/${local.pool}/subject/${sub}" }
    ml_main       = "principal://iam.googleapis.com/${local.pool}/subject/${local.subjects.ml_main}"
    ml_deploy     = { for env, sub in local.subjects.ml_deploy : env => "principal://iam.googleapis.com/${local.pool}/subject/${sub}" }
  }

  state_bucket_resource = "projects/_/buckets/${var.state_bucket}"
}
