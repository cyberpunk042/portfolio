# This repository's own gates. They decide who gets an apply role
# (environment:infra-<scope>), so they live here, applied by an
# administrator, out of reach of the roles they protect. The organisation's
# guardrails are ../github's.

resource "github_repository_vulnerability_alerts" "security" {
  repository = var.security_repository.name
}

# Every apply waits for a security reviewer, who cannot approve their own
# run.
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
    ACCOUNTS               = jsonencode(var.accounts)
    ORGANIZATION_ID        = var.organization_id
    TF_STATE_BUCKET        = var.state_bucket
    TF_PLAN_ROLE_ARN       = aws_iam_role.security["plan"].arn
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
  value         = aws_iam_role.security["apply-${each.key}"].arn
}

# main of this repository: two reviews, one of them by a code owner
# (.github/CODEOWNERS), and the checks passed. What merges is planned again
# and applied after a third look, the environment's.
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
      required_approving_review_count   = 2
      require_code_owner_review         = true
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
