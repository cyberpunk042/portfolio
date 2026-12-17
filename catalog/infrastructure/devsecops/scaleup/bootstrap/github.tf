# This repository's own gates. They decide who gets an apply role
# (environment:infra-<scope>), so they live here, out of reach of the roles
# they protect. The application repository's settings are ../github's.

resource "github_repository_vulnerability_alerts" "security" {
  repository = var.security_repository.name
}

# Every apply waits for a security reviewer, who cannot approve their own
# run: a change to the baseline or to the application's gates is always seen
# by two people (the pull request's approver and the environment's).
resource "github_repository_environment" "infra" {
  for_each = local.scopes

  repository  = var.security_repository.name
  environment = "infra-${each.key}"

  # Admins follow the same gates; a bypass would be an untracked apply.
  can_admins_bypass   = false
  prevent_self_review = true

  reviewers {
    teams = var.security_reviewers.teams
    users = var.security_reviewers.users
  }

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "infra_main" {
  for_each = local.scopes

  repository     = var.security_repository.name
  environment    = github_repository_environment.infra[each.key].environment
  branch_pattern = "main"
}

# Identifiers, not secrets: the workflows read them as `vars.*`. The two App
# private keys are Actions secrets set by hand (README §6.2), so no secret
# ever passes through Terraform or its state.
resource "github_actions_variable" "security" {
  for_each = {
    AWS_REGION             = var.region
    AWS_ACCOUNT_ID         = var.account_id
    TF_STATE_BUCKET        = var.state_bucket
    TF_PLAN_ROLE_ARN       = aws_iam_role.terraform["plan"].arn
    APP_REPOSITORY         = jsonencode(var.app_repository)
    GH_PLAN_APP_CLIENT_ID  = var.github_apps.plan_client_id
    GH_APPLY_APP_CLIENT_ID = var.github_apps.apply_client_id
  }

  repository    = var.security_repository.name
  variable_name = each.key
  value         = each.value
}

# Only the job that passed infra-<scope> sees its apply role.
resource "github_actions_environment_variable" "apply_role" {
  for_each = local.scopes

  repository    = var.security_repository.name
  environment   = github_repository_environment.infra[each.key].environment
  variable_name = "TF_APPLY_ROLE_ARN"
  value         = aws_iam_role.terraform[each.key].arn
}

# main of this repository: reviewed pull requests whose checks passed. What
# merges here is planned again and applied after a second review.
resource "github_repository_ruleset" "security_main" {
  repository  = var.security_repository.name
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
