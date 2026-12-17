# The infrastructure repository's own gates. They decide who gets a hub
# apply role (environment:infra-<scope>), so they live here, out of reach of
# the roles they protect.
resource "github_repository_environment" "infra" {
  for_each = toset(local.scopes)

  repository  = var.infra_repository.name
  environment = "infra-${each.key}"

  # Admins follow the same gates; a bypass would be an untracked change.
  can_admins_bypass   = false
  prevent_self_review = each.key == "production"

  dynamic "reviewers" {
    for_each = each.key == "production" ? [var.change_approvers] : []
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
  for_each = toset(local.scopes)

  repository     = var.infra_repository.name
  environment    = github_repository_environment.infra[each.key].environment
  branch_pattern = "main"
}

# Identifiers, not secrets: the workflows read them as `vars.*`.
resource "github_actions_variable" "infra" {
  for_each = {
    AWS_REGION          = var.region
    ACCOUNTS            = jsonencode(var.accounts)
    HUB_PLAN_ROLE_ARN   = module.hub_plan.arn
    OIDC_SUBJECT_FORMAT = var.subject_format
    APP_REPOSITORY      = jsonencode(var.app_repository)
    GITOPS_REPOSITORY   = jsonencode(var.gitops_repository)
    INFRA_REPOSITORY    = jsonencode(var.infra_repository)
    CHANGE_APPROVERS    = jsonencode(var.change_approvers)
    # Per scope: the account a root of that scope lives in, its state
    # bucket and the two roles a job chains into from the hub.
    TF_TARGETS = jsonencode({
      for scope in local.scopes : scope => {
        account      = var.accounts[scope]
        state_bucket = var.state_buckets[scope]
        plan_role    = local.target_role_arns[scope].plan
        apply_role   = local.target_role_arns[scope].apply
      }
    })
  }

  repository    = var.infra_repository.name
  variable_name = each.key
  value         = each.value
}

resource "github_actions_environment_variable" "hub_apply_role" {
  for_each = toset(local.scopes)

  repository    = var.infra_repository.name
  environment   = github_repository_environment.infra[each.key].environment
  variable_name = "HUB_APPLY_ROLE_ARN"
  value         = module.hub_apply[each.key].arn
}

# main of this repository: reviewed pull requests whose plans and checks
# passed, with an owner of the changed paths among the reviewers
# (.github/CODEOWNERS). What merges here is applied to shared and staging.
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

    required_status_checks {
      # The branch must be up to date with main: its plans are then plans
      # against the state main's apply will meet.
      strict_required_status_checks_policy = true

      required_check {
        context        = "terraform-ok" # .github/workflows/terraform.yml
        integration_id = 15368          # GitHub Actions
      }
    }
  }
}
