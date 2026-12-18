# Unit tests: `terraform test` from envs/production, against mock providers. The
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
  ml_repository        = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  production_reviewers = { teams = [4444] }
}

run "production_follows_the_contract" {
  assert {
    condition = output.environment_variables == {
      CLOUD_RUN_SERVICE    = "churn"
      CLOUD_RUN_RUNTIME_SA = "churn-production-run@acme-ml-prod.iam.gserviceaccount.com"
      GCP_DEPLOY_SA        = "deploy-production@acme-ml-prod.iam.gserviceaccount.com"
      GCP_REGION           = "northamerica-northeast1"
    }
    error_message = "Service name from the pipeline README, identities from bootstrap's naming contract, in the production project."
  }

  assert {
    condition     = length(module.serving.github_environment_reviewers) == 1
    error_message = "production deploys only after a reviewer approves."
  }
}

run "production_requires_a_reviewer" {
  command = plan

  variables {
    production_reviewers = {}
  }

  expect_failures = [var.production_reviewers]
}
