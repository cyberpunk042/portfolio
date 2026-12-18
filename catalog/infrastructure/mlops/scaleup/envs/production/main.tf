# Production: the same module, behind the reviewers of the ML repository's
# production environment, which is also the only way to its deployer.
module "serving" {
  source = "../../modules/serving"

  environment             = "production"
  project_id              = var.projects.production.id
  region                  = var.region
  service_name            = "churn"
  runtime_service_account = "${var.runtime_account_prefix}-production-run@${var.projects.production.id}.iam.gserviceaccount.com"
  deploy_service_account  = "deploy-production@${var.projects.production.id}.iam.gserviceaccount.com"
  ml_repository           = var.ml_repository
  reviewers               = var.production_reviewers
  max_instances           = 10
}
