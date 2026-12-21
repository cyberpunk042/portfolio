# Unit tests: `terraform test` from modules/serving, against mock providers.
mock_provider "google" {
  mock_resource "google_logging_project_sink" {
    defaults = {
      writer_identity = "serviceAccount:service-333333333333@gcp-sa-logging.iam.gserviceaccount.com"
    }
  }
}

mock_provider "github" {}

variables {
  environment             = "production"
  project_id              = "acme-ml-prod"
  region                  = "northamerica-northeast1"
  service_name            = "churn"
  runtime_service_account = "churn-production-run@acme-ml-prod.iam.gserviceaccount.com"
  deploy_service_account  = "deploy-production@acme-ml-prod.iam.gserviceaccount.com"
  ml_repository           = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  reviewers               = { teams = [4444] }
}

run "deployer_can_deploy_this_service_only" {
  assert {
    condition = (
      google_cloud_run_v2_service_iam_member.deployer.role == "roles/run.developer" &&
      google_cloud_run_v2_service_iam_member.deployer.name == "churn" &&
      google_cloud_run_v2_service_iam_member.deployer.member == "serviceAccount:deploy-production@acme-ml-prod.iam.gserviceaccount.com"
    )
    error_message = "Cloud Run Developer on this one service, not the project."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].service_account == "churn-production-run@acme-ml-prod.iam.gserviceaccount.com" && google_cloud_run_v2_service.this.project == "acme-ml-prod"
    error_message = "The service runs as its environment's runtime identity, in its environment's project."
  }
}

run "service_shape" {
  assert {
    condition     = google_cloud_run_v2_service.this.deletion_protection && google_cloud_run_v2_service.this.template[0].scaling[0].max_instance_count == 10
    error_message = "Protected and capped."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].containers[0].resources[0].limits.memory == "1Gi"
    error_message = "The pipeline's --memory=1Gi."
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.public) == 1
    error_message = "The smoke test calls the candidate without credentials."
  }
}

run "production_environment_has_its_gate" {
  assert {
    condition     = github_repository_environment.this.environment == "production" && github_repository_environment.this.prevent_self_review && !github_repository_environment.this.can_admins_bypass
    error_message = "production: reviewers who are not the author, no admin bypass."
  }

  assert {
    condition     = length(github_repository_environment.this.reviewers) == 1 && github_repository_environment_deployment_policy.main.branch_pattern == "main"
    error_message = "Required reviewers, and main only."
  }

  assert {
    condition = output.environment_variables == {
      CLOUD_RUN_SERVICE    = "churn"
      CLOUD_RUN_RUNTIME_SA = "churn-production-run@acme-ml-prod.iam.gserviceaccount.com"
      GCP_DEPLOY_SA        = "deploy-production@acme-ml-prod.iam.gserviceaccount.com"
      GCP_REGION           = "northamerica-northeast1"
    }
    error_message = "The environment variables of pipeline README §5.2, with the environment's own deployer."
  }
}

run "staging_has_no_reviewers" {
  variables {
    environment  = "staging"
    service_name = "churn-staging"
    reviewers    = null
  }

  assert {
    condition     = length(github_repository_environment.this.reviewers) == 0 && !github_repository_environment.this.prevent_self_review
    error_message = "staging deploys without a human gate; production has one."
  }

  assert {
    condition     = google_bigquery_dataset.predictions.dataset_id == "churn_staging_predictions"
    error_message = "Dataset IDs derive from the service name, so environments never collide in one project."
  }
}

run "prediction_log_like_startup" {
  assert {
    condition     = google_logging_project_sink.predictions.filter == "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"churn\" AND logName=\"projects/acme-ml-prod/logs/run.googleapis.com%2Fstdout\" AND jsonPayload.event=\"prediction\""
    error_message = "Only this service's prediction lines."
  }

  assert {
    condition     = google_logging_project_sink.predictions.bigquery_options[0].use_partitioned_tables && google_logging_project_sink.predictions.unique_writer_identity
    error_message = "Partitioned tables, written by the project's Logging service agent."
  }

  assert {
    condition     = google_bigquery_dataset_iam_member.sink_writer.member == "serviceAccount:service-333333333333@gcp-sa-logging.iam.gserviceaccount.com" && google_bigquery_dataset_iam_member.sink_writer.role == "roles/bigquery.dataEditor"
    error_message = "The sink writes to its dataset only."
  }

  assert {
    condition     = google_bigquery_dataset.predictions.default_partition_expiration_ms == 90 * 86400000 && !google_bigquery_dataset.predictions.delete_contents_on_destroy
    error_message = "Retention enforced, history kept on destroy."
  }
}

run "rejects_another_environment_name" {
  command = plan

  variables {
    environment = "prod"
  }

  expect_failures = [var.environment]
}
