# Unit tests: `terraform test` from ml/platform, against a mock provider.
mock_provider "google" {
  mock_resource "google_compute_network" {
    defaults = {
      id = "projects/acme-ml/global/networks/ml"
    }
  }

  mock_resource "google_compute_subnetwork" {
    defaults = {
      id = "projects/acme-ml/regions/northamerica-northeast1/subnetworks/ml"
    }
  }

  mock_resource "google_sql_database_instance" {
    defaults = {
      connection_name = "acme-ml:northamerica-northeast1:mlflow"
    }
  }
}

variables {
  projects = {
    security = { id = "acme-ml-security", number = "111111111111" }
    ml       = { id = "acme-ml", number = "222222222222" }
    training = { id = "acme-ml-training", number = "333333333333" }
    serving  = { id = "acme-ml-serving", number = "444444444444" }
  }
}

run "everything_at_rest_uses_a_customer_key" {
  assert {
    condition     = alltrue([for b in google_storage_bucket.this : b.encryption[0].default_kms_key_name == "projects/acme-ml-security/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/ml-artifacts"])
    error_message = "Data, models and samples: the ml-artifacts key."
  }

  assert {
    condition = (
      google_artifact_registry_repository.models.kms_key_name == google_artifact_registry_repository.ghcr.kms_key_name &&
      google_artifact_registry_repository.models.kms_key_name == "projects/acme-ml-security/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/ml-artifacts"
    )
    error_message = "Images: the ml-artifacts key."
  }

  assert {
    condition     = google_sql_database_instance.mlflow.encryption_key_name == "projects/acme-ml-security/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/ml-database"
    error_message = "The registry database: its own key."
  }
}

run "database_is_private_highly_available_and_passwordless" {
  assert {
    condition = (
      !google_sql_database_instance.mlflow.settings[0].ip_configuration[0].ipv4_enabled &&
      google_sql_database_instance.mlflow.settings[0].ip_configuration[0].private_network == "projects/acme-ml/global/networks/ml" &&
      google_sql_database_instance.mlflow.settings[0].connector_enforcement == "REQUIRED"
    )
    error_message = "No public IP; connectors only."
  }

  assert {
    condition     = google_sql_database_instance.mlflow.settings[0].ip_configuration[0].ssl_mode == "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    error_message = "Every connection presents a client certificate (the proxy's)."
  }

  assert {
    condition     = google_sql_database_instance.mlflow.settings[0].availability_type == "REGIONAL"
    error_message = "A standby in another zone."
  }

  assert {
    condition     = contains([for f in google_sql_database_instance.mlflow.settings[0].database_flags : "${f.name}=${f.value}"], "cloudsql.iam_authentication=on")
    error_message = "IAM database authentication is on."
  }

  assert {
    condition = (
      google_sql_user.mlflow.type == "CLOUD_IAM_SERVICE_ACCOUNT" &&
      google_sql_user.mlflow.name == "mlflow-server@acme-ml.iam" &&
      google_sql_user.mlflow.password == null
    )
    error_message = "MLflow's database user is its service account, with no password."
  }
}

run "mlflow_reaches_its_database_through_the_proxy" {
  assert {
    condition     = tolist(google_cloud_run_v2_service.mlflow.template[0].containers[0].depends_on) == tolist(["cloud-sql-proxy"])
    error_message = "MLflow starts after the proxy is ready."
  }

  assert {
    condition = alltrue([
      for flag in ["--private-ip", "--auto-iam-authn", "--address=127.0.0.1", "acme-ml:northamerica-northeast1:mlflow"] :
      contains(google_cloud_run_v2_service.mlflow.template[0].containers[1].args, flag)
    ])
    error_message = "The proxy uses the private IP, logs in with IAM and listens on localhost only."
  }

  assert {
    condition     = one([for e in google_cloud_run_v2_service.mlflow.template[0].containers[0].env : e.value if e.name == "MLFLOW_BACKEND_STORE_URI"]) == "postgresql+psycopg2://mlflow-server%40acme-ml.iam@127.0.0.1:5432/mlflow"
    error_message = "No password in the URI; the user name is URL-encoded."
  }

  assert {
    condition     = google_cloud_run_v2_service.mlflow.template[0].vpc_access[0].egress == "PRIVATE_RANGES_ONLY"
    error_message = "Direct VPC egress for the database only."
  }

  assert {
    condition     = toset([for m in google_cloud_run_v2_service_iam_member.mlflow_invoker : m.member]) == toset(["serviceAccount:ml-reader@acme-ml.iam.gserviceaccount.com", "serviceAccount:ml-trainer@acme-ml.iam.gserviceaccount.com"])
    error_message = "Only the reader and the trainer may call MLflow."
  }
}

run "data_can_be_added_never_rewritten" {
  assert {
    condition = toset([
      for k, g in local.bucket_grants : k if g.role == "roles/storage.objectUser" || g.role == "roles/storage.objectAdmin" || g.role == "roles/storage.admin"
    ]) == toset(["mlflow/mlflow/objectUser"])
    error_message = "Only MLflow may delete (its own artifacts); every other writer can only add."
  }

  assert {
    condition     = google_storage_bucket_iam_member.this["inference/exporter/objectCreator"].member == "principal://iam.googleapis.com/projects/444444444444/locations/global/workloadIdentityPools/acme-ml-serving.svc.id.goog/subject/ns/churn-production/sa/inference-exporter"
    error_message = "Samples are written by one Kubernetes service account of the serving cluster."
  }

  assert {
    condition     = alltrue([for b in google_storage_bucket.this : b.public_access_prevention == "enforced" && b.versioning[0].enabled])
    error_message = "Never public, always versioned."
  }
}

run "nodes_pull_only_what_they_run" {
  assert {
    condition     = google_artifact_registry_repository_iam_member.models["serving-nodes/reader"].member == "serviceAccount:gke-nodes@acme-ml-serving.iam.gserviceaccount.com"
    error_message = "Only the serving cluster pulls model images; the training cluster does not."
  }

  assert {
    condition     = google_artifact_registry_repository.models.docker_config[0].immutable_tags
    error_message = "Tags never move."
  }
}
