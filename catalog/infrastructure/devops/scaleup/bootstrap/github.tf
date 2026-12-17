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

# Identifiers, not secrets: the workflow reads them as `vars.*`.
resource "github_actions_variable" "infra" {
  for_each = {
    AWS_REGION            = var.region
    TF_STATE_BUCKET       = var.state_bucket
    TF_PLAN_ROLE_ARN      = module.plan_role.arn
    AWS_OIDC_PROVIDER_ARN = aws_iam_openid_connect_provider.github.arn
    AWS_BOUNDARY_ARN      = aws_iam_policy.boundary.arn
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
