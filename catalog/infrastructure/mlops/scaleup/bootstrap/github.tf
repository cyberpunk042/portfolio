# This repository's own gates. They decide which job may impersonate an apply
# identity (environment:infra-<scope>), so they live here, out of reach of
# the identities they protect.
resource "github_repository_environment" "infra" {
  for_each = local.scopes

  repository  = var.infra_repository.name
  environment = "infra-${each.key}"

  # Admins follow the same gates; a bypass would be an untracked apply.
  can_admins_bypass   = false
  prevent_self_review = each.key == "production"

  dynamic "reviewers" {
    for_each = each.key == "production" ? [var.production_reviewers] : []
    content {
      teams = reviewers.value.teams
      users = reviewers.value.users
    }
  }

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "infra_main" {
  for_each = local.scopes

  repository     = var.infra_repository.name
  environment    = github_repository_environment.infra[each.key].environment
  branch_pattern = "main"
}

# Identifiers, not secrets: the workflows read them as `vars.*` and pass them
# to every root as TF_VAR_*.
resource "github_actions_variable" "infra" {
  for_each = {
    GCP_REGION           = var.region
    GCP_WIF_PROVIDER     = google_iam_workload_identity_pool_provider.github.name
    GCP_PROJECTS         = jsonencode({ for key, p in data.google_project.this : key => { id = p.project_id, number = p.number } })
    TF_STATE_BUCKET      = google_storage_bucket.state.name
    TF_PLAN_SA           = google_service_account.tf_plan.email
    ML_REPOSITORY        = jsonencode(var.ml_repository)
    PRODUCTION_REVIEWERS = jsonencode(var.production_reviewers)
  }

  repository    = var.infra_repository.name
  variable_name = each.key
  value         = each.value
}

resource "github_actions_environment_variable" "apply_sa" {
  for_each = local.scopes

  repository    = var.infra_repository.name
  environment   = github_repository_environment.infra[each.key].environment
  variable_name = "TF_APPLY_SA"
  value         = google_service_account.tf_apply[each.key].email
}

# main of this repository: reviewed pull requests whose checks passed. What
# merges here is applied.
resource "github_repository_ruleset" "infra_main" {
  repository  = var.infra_repository.name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 1
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    required_status_checks {
      strict_required_status_checks_policy = true

      required_check {
        context        = "terraform-ok" # .github/workflows/terraform.yml
        integration_id = 15368          # GitHub Actions
      }
    }
  }
}
