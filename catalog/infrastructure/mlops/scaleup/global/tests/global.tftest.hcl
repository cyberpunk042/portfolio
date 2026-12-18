# Unit tests: `terraform test` from global/, against mock providers.
mock_provider "google" {
  mock_resource "google_sql_database_instance" {
    defaults = {
      connection_name = "acme-ml-shared:northamerica-northeast1:mlflow"
    }
  }

  mock_resource "google_secret_manager_secret_version" {
    defaults = {
      version = "1"
    }
  }
}

mock_provider "random" {}
mock_provider "github" {}

variables {
  projects = {
    shared     = { id = "acme-ml-shared", number = "111111111111" }
    staging    = { id = "acme-ml-staging", number = "222222222222" }
    production = { id = "acme-ml-prod", number = "333333333333" }
  }
  ml_repository              = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  workload_identity_provider = "projects/111111111111/locations/global/workloadIdentityPools/github/providers/github"
}

run "database_password_never_reaches_the_state" {
  assert {
    condition     = google_sql_user.mlflow.password == null && google_sql_user.mlflow.password_wo_version == 1
    error_message = "The database password is write-only: no `password` attribute, a version to rotate it."
  }

  assert {
    condition     = google_secret_manager_secret_version.mlflow_db_password.secret_data == null && google_secret_manager_secret_version.mlflow_db_password.secret_data_wo_version == "1"
    error_message = "The secret's value is write-only too, with the same version."
  }
}

run "database_accepts_connectors_only" {
  assert {
    condition     = google_sql_database_instance.mlflow.settings[0].connector_enforcement == "REQUIRED"
    error_message = "Only Cloud SQL connectors (IAM-authenticated) may connect."
  }

  assert {
    condition     = length(google_sql_database_instance.mlflow.settings[0].ip_configuration[0].authorized_networks) == 0 && google_sql_database_instance.mlflow.settings[0].ip_configuration[0].ssl_mode == "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    error_message = "No authorized network may reach the public IP directly; connections are encrypted and carry a client certificate."
  }

  assert {
    condition = alltrue([for name, value in {
      log_connections           = "on"
      log_disconnections        = "on"
      log_statement             = "ddl"
      "cloudsql.enable_pgaudit" = "on"
    } : contains([for f in google_sql_database_instance.mlflow.settings[0].database_flags : "${f.name}=${f.value}"], "${name}=${value}")])
    error_message = "Connections, schema changes and pgaudit are logged."
  }

  assert {
    condition     = google_sql_database_instance.mlflow.deletion_protection && google_sql_database_instance.mlflow.settings[0].deletion_protection_enabled
    error_message = "The registry's database is protected in Terraform and in the Cloud SQL API."
  }

  assert {
    condition     = google_sql_database_instance.mlflow.settings[0].backup_configuration[0].point_in_time_recovery_enabled
    error_message = "Point-in-time recovery: the registry says which model is in production."
  }
}

run "mlflow_sits_behind_cloud_run_iam" {
  assert {
    condition     = toset([for m in google_cloud_run_v2_service_iam_member.mlflow_invoker : m.member]) == toset(["serviceAccount:ml-reader@acme-ml-shared.iam.gserviceaccount.com", "serviceAccount:ml-trainer@acme-ml-shared.iam.gserviceaccount.com"])
    error_message = "Only the reader and the trainer may invoke MLflow; never allUsers."
  }

  assert {
    condition     = !google_cloud_run_v2_service.mlflow.invoker_iam_disabled && google_cloud_run_v2_service.mlflow.deletion_protection
    error_message = "Invoker IAM is enforced, and the service is protected."
  }

  assert {
    condition     = google_cloud_run_v2_service.mlflow.template[0].service_account == "mlflow-server@acme-ml-shared.iam.gserviceaccount.com"
    error_message = "MLflow runs as the identity bootstrap created for it."
  }
}

run "mlflow_configuration_holds_no_secret" {
  assert {
    condition     = one([for e in google_cloud_run_v2_service.mlflow.template[0].containers[0].env : e.value if e.name == "MLFLOW_BACKEND_STORE_URI"]) == "postgresql+psycopg2://mlflow@/mlflow?host=/cloudsql/acme-ml-shared:northamerica-northeast1:mlflow"
    error_message = "The backend URI names the user and the Auth Proxy socket, no password."
  }

  assert {
    condition     = one([for e in google_cloud_run_v2_service.mlflow.template[0].containers[0].env : e.value_source[0].secret_key_ref[0].version if e.name == "PGPASSWORD"]) == "1"
    error_message = "PGPASSWORD comes from Secret Manager, at a pinned version, so a rotation rolls out a new revision."
  }

  assert {
    condition     = one([for e in google_cloud_run_v2_service.mlflow.template[0].containers[0].env : e.value if e.name == "MLFLOW_SERVER_ALLOWED_HOSTS"]) == "mlflow-111111111111.northamerica-northeast1.run.app"
    error_message = "MLflow accepts only its deterministic Cloud Run host."
  }

  assert {
    condition     = google_cloud_run_v2_service.mlflow.template[0].containers[0].image == "northamerica-northeast1-docker.pkg.dev/acme-ml-shared/ghcr/mlflow/mlflow:v3.18.2-full@sha256:8a1fa99ceb6270c6b967073de710ca2c6fa8a91849cd5053cfabd149071e4cd7"
    error_message = "MLflow's image is pulled through the ghcr remote repository, pinned by digest."
  }

  assert {
    condition     = google_artifact_registry_repository.ghcr.remote_repository_config[0].docker_repository[0].custom_repository[0].uri == "https://ghcr.io"
    error_message = "The remote repository caches ghcr.io."
  }
}

run "dvc_history_can_grow_but_not_be_rewritten" {
  assert {
    condition = toset([for g in google_storage_bucket_iam_member.dvc : "${g.member} ${g.role}"]) == toset([
      "serviceAccount:ml-reader@acme-ml-shared.iam.gserviceaccount.com roles/storage.objectViewer",
      "serviceAccount:ml-trainer@acme-ml-shared.iam.gserviceaccount.com roles/storage.objectViewer",
      "serviceAccount:ml-trainer@acme-ml-shared.iam.gserviceaccount.com roles/storage.objectCreator",
    ])
    error_message = "Pull requests read; main adds. Nobody in CI can delete or replace a data version."
  }

  assert {
    condition     = google_storage_bucket.dvc.versioning[0].enabled && !google_storage_bucket.dvc.force_destroy && google_storage_bucket.dvc.public_access_prevention == "enforced"
    error_message = "The DVC remote is versioned, private, and not destroyed with its contents."
  }

  assert {
    condition     = google_storage_bucket.dvc.name == "acme-ml-shared-dvc"
    error_message = "Default bucket name: <shared project>-dvc."
  }
}

run "registry_access_is_per_role" {
  assert {
    condition     = google_artifact_registry_repository_iam_member.builder_push.member == "serviceAccount:ml-builder@acme-ml-shared.iam.gserviceaccount.com" && google_artifact_registry_repository_iam_member.builder_push.role == "roles/artifactregistry.writer"
    error_message = "Only the builder (main) pushes images."
  }

  assert {
    condition = toset([for g in google_artifact_registry_repository_iam_member.deploy_pull : g.member]) == toset([
      "serviceAccount:deploy-staging@acme-ml-staging.iam.gserviceaccount.com",
      "serviceAccount:deploy-production@acme-ml-prod.iam.gserviceaccount.com",
      "serviceAccount:service-222222222222@serverless-robot-prod.iam.gserviceaccount.com",
      "serviceAccount:service-333333333333@serverless-robot-prod.iam.gserviceaccount.com",
    ])
    error_message = "Each environment's deployer and Cloud Run service agent may pull, as Cloud Run requires for cross-project images."
  }

  assert {
    condition     = google_artifact_registry_repository.models.docker_config[0].immutable_tags
    error_message = "Image tags never move: both environments deploy one digest."
  }
}

run "ml_repository_gets_the_pipelines_variables" {
  assert {
    condition = toset(keys(output.ml_repository_variables)) == toset([
      "GCP_WIF_PROVIDER", "GCP_ML_READER_SA", "GCP_ML_TRAINER_SA", "GCP_DEPLOY_SA",
      "MLFLOW_TRACKING_URI", "DVC_REMOTE_URL", "GCP_PROJECT_ID", "GCP_REGION", "GAR_REPOSITORY",
    ])
    error_message = "Exactly the repository variables of pipeline README §5.1."
  }

  assert {
    condition     = output.ml_repository_variables.MLFLOW_TRACKING_URI == "https://mlflow-111111111111.northamerica-northeast1.run.app" && output.ml_repository_variables.DVC_REMOTE_URL == "gs://acme-ml-shared-dvc/churn"
    error_message = "Tracking URI and DVC remote follow the deterministic URL and the bucket."
  }

  assert {
    condition     = output.ml_repository_variables.GCP_DEPLOY_SA == "ml-builder@acme-ml-shared.iam.gserviceaccount.com"
    error_message = "At repository level, GCP_DEPLOY_SA is the build job's identity; environments override it."
  }

  assert {
    condition     = toset([for c in github_repository_ruleset.main.rules[0].required_status_checks[0].required_check : c.context]) == toset(["Lint & tests", "Reproduce & compare with champion"])
    error_message = "main requires the pipeline's quality and model-gate checks."
  }
}

run "rejects_an_image_without_digest" {
  command = plan

  variables {
    mlflow_image = { path = "mlflow/mlflow", tag = "v3.18.2-full", digest = "latest" }
  }

  expect_failures = [var.mlflow_image]
}
