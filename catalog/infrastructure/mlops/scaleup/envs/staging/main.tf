# Staging: the first environment a registered model reaches, without a human
# gate. Service and identities follow the pipeline README's example names.
module "serving" {
  source = "../../modules/serving"

  environment             = "staging"
  project_id              = var.projects.staging.id
  region                  = var.region
  service_name            = "churn-staging"
  runtime_service_account = "${var.runtime_account_prefix}-staging-run@${var.projects.staging.id}.iam.gserviceaccount.com"
  deploy_service_account  = "deploy-staging@${var.projects.staging.id}.iam.gserviceaccount.com"
  ml_repository           = var.ml_repository
  reviewers               = null
  max_instances           = 2
}
