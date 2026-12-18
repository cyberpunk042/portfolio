# Unit tests: `terraform test` from envs/staging, against mock providers. The
# module has its own tests; these check what this root decides.
mock_provider "google" {
  mock_resource "google_logging_project_sink" {
    defaults = {
      writer_identity = "serviceAccount:service-222222222222@gcp-sa-logging.iam.gserviceaccount.com"
    }
  }
}

mock_provider "github" {}

variables {
  projects = {
    shared     = { id = "acme-ml-shared", number = "111111111111" }
    staging    = { id = "acme-ml-staging", number = "222222222222" }
    production = { id = "acme-ml-prod", number = "333333333333" }
  }
  ml_repository = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }

}

run "staging_follows_the_contract" {
  assert {
    condition = output.environment_variables == {
      CLOUD_RUN_SERVICE    = "churn-staging"
      CLOUD_RUN_RUNTIME_SA = "churn-staging-run@acme-ml-staging.iam.gserviceaccount.com"
      GCP_DEPLOY_SA        = "deploy-staging@acme-ml-staging.iam.gserviceaccount.com"
      GCP_REGION           = "northamerica-northeast1"
    }
    error_message = "Service name from the pipeline README, identities from bootstrap's naming contract, in the staging project."
  }

  assert {
    condition     = length(module.serving.github_environment_reviewers) == 0
    error_message = "staging has no reviewers."
  }
}
