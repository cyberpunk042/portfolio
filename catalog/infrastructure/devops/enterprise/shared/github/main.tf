locals {
  # Created by shared/registry under fixed names, in the shared-services
  # account; derived rather than read from its state.
  build_role_arn = "arn:aws:iam::${var.accounts.shared}:role/platform/build"
  ecr_registry   = "${var.accounts.shared}.dkr.ecr.${var.region}.amazonaws.com"

  # The pipeline's repository-level contract (its README §6). The App's
  # private key, GITOPS_APP_PRIVATE_KEY, is the one secret: set by hand on
  # the staging and production environments, never in Terraform state.
  app_variables = {
    AWS_REGION           = var.region
    AWS_BUILD_ROLE_ARN   = local.build_role_arn
    ECR_REGISTRY         = local.ecr_registry
    GITOPS_REPOSITORY    = var.gitops_repository.name
    GITOPS_APP_CLIENT_ID = var.gitops_app.client_id
  }
}

resource "github_actions_variable" "app" {
  for_each = local.app_variables

  repository    = var.app_repository.name
  variable_name = each.key
  value         = each.value
}

# release.yml deploys to staging, promote.yml to production; only main may
# do either, and production needs a change approver who is not the person
# who asked for the promotion.
resource "github_repository_environment" "app" {
  for_each = toset(["staging", "production"])

  repository          = var.app_repository.name
  environment         = each.key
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

resource "github_repository_environment_deployment_policy" "app_main" {
  for_each = github_repository_environment.app

  repository     = var.app_repository.name
  environment    = each.value.environment
  branch_pattern = "main"
}
