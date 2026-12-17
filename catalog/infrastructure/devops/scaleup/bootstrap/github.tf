# The infrastructure repository's own gates. They decide who gets an apply
# role (environment:infra-<scope>), so they live here, out of reach of the
# roles they protect.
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

# Identifiers, not secrets: the workflow reads them as `vars.*` and passes
# them to every root as TF_VAR_*. Role, boundary and OIDC provider ARNs are
# not among them: each root derives them from the account ID and the fixed
# names below (locals.tf), so a pull-request plan sees the same values as
# an apply.
resource "github_actions_variable" "infra" {
  for_each = {
    AWS_REGION           = var.region
    TF_STATE_BUCKET      = var.state_bucket
    TF_PLAN_ROLE_ARN     = module.plan_role.arn
    APP_REPOSITORY       = jsonencode(var.app_repository)
    OIDC_SUBJECT_FORMAT  = var.subject_format
    PRODUCTION_REVIEWERS = jsonencode(var.production_reviewers)
  }

  repository    = var.infra_repository.name
  variable_name = each.key
  value         = each.value
}

resource "github_actions_environment_variable" "apply_role" {
  for_each = local.scopes

  repository    = var.infra_repository.name
  environment   = github_repository_environment.infra[each.key].environment
  variable_name = "TF_APPLY_ROLE_ARN"
  value         = module.apply_role[each.key].arn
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
