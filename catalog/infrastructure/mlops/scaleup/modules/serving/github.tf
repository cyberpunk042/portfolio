# The ML repository's GitHub environment: the gate in front of this
# environment's deployer (bootstrap/ binds it to environment:<name>), and
# the variables _deploy.yml reads. Environment variables override the
# repository's, so GCP_DEPLOY_SA here replaces the builder's.
resource "github_repository_environment" "this" {
  repository  = var.ml_repository.name
  environment = var.environment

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
  repository     = var.ml_repository.name
  environment    = github_repository_environment.this.environment
  branch_pattern = "main"
}

resource "github_actions_environment_variable" "this" {
  for_each = local.environment_variables

  repository    = var.ml_repository.name
  environment   = github_repository_environment.this.environment
  variable_name = each.key
  value         = each.value
}

locals {
  environment_variables = {
    CLOUD_RUN_SERVICE    = google_cloud_run_v2_service.this.name
    CLOUD_RUN_RUNTIME_SA = var.runtime_service_account
    GCP_DEPLOY_SA        = var.deploy_service_account
    GCP_REGION           = var.region
  }
}
