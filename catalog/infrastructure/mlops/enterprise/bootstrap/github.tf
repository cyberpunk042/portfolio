# This repository's own gates. They decide which job may impersonate an
# apply identity (environment:infra-<scope>), so they live here, out of reach
# of the identities they protect.
resource "github_repository_environment" "infra" {
  for_each = local.scopes

  repository  = var.infra_repository.name
  environment = "infra-${each.key}"

  # Admins follow the same gates; a bypass would be an untracked change.
  can_admins_bypass   = false
  prevent_self_review = contains(local.production_scopes, each.key)

  dynamic "reviewers" {
    for_each = contains(local.production_scopes, each.key) ? [var.change_approvers] : []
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
    GCP_REGION          = var.region
    GCP_WIF_PROVIDER    = google_iam_workload_identity_pool_provider.github.name
    GCP_PROJECTS        = jsonencode({ for key, p in data.google_project.this : key => { id = p.project_id, number = p.number } })
    TF_STATE_BUCKET     = google_storage_bucket.state.name
    TF_PLAN_SA          = google_service_account.tf_plan.email
    ML_REPOSITORY       = jsonencode(var.ml_repository)
    GITOPS_REPOSITORY   = var.gitops_repository
    CHANGE_APPROVERS    = jsonencode(var.change_approvers)
    OIDC_SUBJECT_FORMAT = var.subject_format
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

# main of this repository: reviewed pull requests, a code owner's approval
# for the paths CODEOWNERS names, and a merge queue that plans the merged
# result before it lands. What merges here is applied (training) or ready to
# apply (production scopes, production.yml).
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
      require_code_owner_review         = true
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    # One pull request at a time reaches main, after terraform-ok passed on
    # the merged result; two changes that each plan cleanly alone are never
    # applied untested together.
    merge_queue {
      merge_method                      = "SQUASH"
      grouping_strategy                 = "ALLGREEN"
      max_entries_to_build              = 1
      min_entries_to_merge              = 1
      max_entries_to_merge              = 1
      min_entries_to_merge_wait_minutes = 0
      check_response_timeout_minutes    = 60
    }

    required_status_checks {
      # The queue tests the merged result; an up-to-date branch on top would
      # only make authors rebase for nothing.
      strict_required_status_checks_policy = false

      required_check {
        context        = "terraform-ok" # .github/workflows/terraform.yml
        integration_id = 15368          # GitHub Actions
      }
    }
  }
}
