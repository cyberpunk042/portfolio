# The application repository's GitHub environment: the gate in front of the
# deploy role, and the variables the deploy job reads.
resource "github_repository_environment" "this" {
  repository  = var.app_repository.name
  environment = var.name

  can_admins_bypass   = false
  prevent_self_review = var.reviewers != null

  dynamic "reviewers" {
    for_each = var.reviewers == null ? [] : [var.reviewers]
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

resource "github_repository_environment_deployment_policy" "main" {
  repository     = var.app_repository.name
  environment    = github_repository_environment.this.environment
  branch_pattern = "main"
}

resource "github_actions_environment_variable" "this" {
  for_each = {
    AWS_DEPLOY_ROLE_ARN = module.deploy_role.arn
    EKS_CLUSTER         = module.eks.name
    APP_URL             = var.app_url
  }

  repository    = var.app_repository.name
  environment   = github_repository_environment.this.environment
  variable_name = each.key
  value         = each.value
}
