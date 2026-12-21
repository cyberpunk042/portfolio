# -----------------------------------------------------------------------------
# MLflow: tracking server and model registry (pipeline README §6 step 1).
#
#   CI ──ID token (audience = URL)──▶ Cloud Run IAM ──▶ MLflow ──▶ Cloud SQL
#                                                         │        (connector only)
#                                                         └──────▶ artifacts bucket
#
# No MLflow password exists: Cloud Run checks a short-lived Google ID token
# before a request reaches MLflow. The database password exists, but only in
# Cloud SQL and Secret Manager, written once through write-only arguments.
# -----------------------------------------------------------------------------

# Accepted: the instance has a public IP but no authorized networks, and
# connector enforcement is REQUIRED (below), so nothing reaches PostgreSQL
# except through a Cloud SQL connector that checks IAM first. The same
# decision is the CKV_GCP_60 skip inside the resource; README §8.
#trivy:ignore:GCP-0017
resource "google_sql_database_instance" "mlflow" {
  #checkov:skip=CKV_GCP_60:The public IP has no authorized networks and connector enforcement is REQUIRED: only the Cloud SQL Auth Proxy, with IAM, can connect (Cloud Run's built-in connection uses it). A private IP needs a VPC and private services access, which this tier does not otherwise have; the Enterprise tier uses one.
  #checkov:skip=CKV_GCP_79:POSTGRES_17 is deliberate: a version Cloud SQL supports for years, not the newest major the day it ships.
  name             = "mlflow"
  database_version = "POSTGRES_17"
  region           = var.region

  # Terraform refuses to destroy it, and so does the Cloud SQL API.
  deletion_protection = true

  settings {
    tier                        = var.mlflow_db_tier
    edition                     = "ENTERPRISE"
    availability_type           = "ZONAL" # a regional (HA) instance is the Enterprise tier's
    deletion_protection_enabled = true
    disk_type                   = "PD_SSD"
    disk_autoresize             = true

    # The registry is the record of which model is in production: daily
    # backups and point-in-time recovery within the last week.
    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 14
      }
    }

    ip_configuration {
      ipv4_enabled = true # no authorized networks: see the skip above
      # Connectors present an ephemeral client certificate, so they meet the
      # strictest mode; anything else is refused before PostgreSQL.
      ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }

    # Refuse every connection that does not come through a Cloud SQL
    # connector (Auth Proxy or language connector), which authenticate with
    # IAM (roles/cloudsql.client) before the password is even tried.
    connector_enforcement = "REQUIRED"

    maintenance_window {
      day          = 7 # Sunday
      hour         = 4
      update_track = "stable"
    }

    # PostgreSQL logging the CIS benchmark asks for; the logs go to Cloud
    # Logging. Written out flag by flag (not a dynamic block) so a reviewer
    # and the scanners read the same thing.
    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_min_messages"
      value = "warning"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
    database_flags {
      name  = "log_hostname"
      value = "on"
    }
    database_flags {
      name  = "log_error_verbosity"
      value = "default"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl" # schema changes (MLflow migrations), not every query
    }
    database_flags {
      name  = "log_duration"
      value = "on"
    }
    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = false
      record_client_address   = false
    }
  }
}

resource "google_sql_database" "mlflow" {
  name     = "mlflow"
  instance = google_sql_database_instance.mlflow.name
}

# The password: generated during the apply, handed to two write-only
# arguments, and never stored by Terraform. Changing
# var.mlflow_db_password_version writes a new one to both.
ephemeral "random_password" "mlflow_db" {
  length  = 40
  special = false # it is read by libpq from PGPASSWORD; letters and digits avoid any quoting question
}

resource "google_sql_user" "mlflow" {
  name     = "mlflow"
  instance = google_sql_database_instance.mlflow.name

  password_wo         = ephemeral.random_password.mlflow_db.result
  password_wo_version = var.mlflow_db_password_version
}

resource "google_secret_manager_secret" "mlflow_db_password" {
  secret_id = "mlflow-db-password"

  # Stored in the region MLflow runs in, not replicated around the world.
  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  deletion_protection = true
}

resource "google_secret_manager_secret_version" "mlflow_db_password" {
  secret = google_secret_manager_secret.mlflow_db_password.id

  secret_data_wo         = ephemeral.random_password.mlflow_db.result
  secret_data_wo_version = tostring(var.mlflow_db_password_version)

  # The database user must have the new password before a revision reads it.
  depends_on = [google_sql_user.mlflow]
}

resource "google_secret_manager_secret_iam_member" "mlflow_db_password" {
  secret_id = google_secret_manager_secret.mlflow_db_password.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${local.sa.mlflow}"
}

# Artifacts and registered models. Clients upload and download through the
# server (MLflow's default --serve-artifacts), so only MLflow's identity has
# access: CI needs no bucket credentials for models.
# No usage-log bucket (GCP-0077): Cloud Audit Logs record every read and
# write here (bootstrap/audit.tf), which Google recommends "in most cases"
# over usage logs (cloud.google.com/storage/docs/access-logs).
#trivy:ignore:GCP-0066
#trivy:ignore:GCP-0077
resource "google_storage_bucket" "mlflow" {
  #checkov:skip=CKV_GCP_62:Access to this bucket is recorded by Cloud Audit Logs (Data Access for Cloud Storage), which bootstrap/audit.tf enables for the shared project; Google recommends them over usage-log buckets.
  name     = local.mlflow_artifacts_bucket
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  soft_delete_policy {
    retention_duration_seconds = 7 * 86400
  }

  lifecycle {
    prevent_destroy = true
  }
}

# objectUser: MLflow writes, reads, lists and, when a run is deleted for
# good, deletes its artifacts.
resource "google_storage_bucket_iam_member" "mlflow" {
  bucket = google_storage_bucket.mlflow.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${local.sa.mlflow}"
}

resource "google_cloud_run_v2_service" "mlflow" {
  name     = local.mlflow_name
  location = var.region

  # Reached from GitHub-hosted runners, so not internal-only; IAM decides who
  # gets through (no allUsers binding exists, and invoker IAM is enforced).
  ingress              = "INGRESS_TRAFFIC_ALL"
  invoker_iam_disabled = false
  deletion_protection  = true

  template {
    service_account = local.sa.mlflow
    timeout         = "300s" # model uploads and downloads pass through the server

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.mlflow.connection_name]
      }
    }

    containers {
      image   = "${var.region}-docker.pkg.dev/${local.shared}/${google_artifact_registry_repository.ghcr.repository_id}/${var.mlflow_image.path}:${var.mlflow_image.tag}@${var.mlflow_image.digest}"
      command = ["mlflow"]
      args    = ["server", "--host", "0.0.0.0", "--port", "8080"]

      ports {
        container_port = 8080
      }

      # No password in the URI: libpq reads PGPASSWORD from the environment.
      # The socket is the Auth Proxy that Cloud Run runs for the volume.
      env {
        name  = "MLFLOW_BACKEND_STORE_URI"
        value = "postgresql+psycopg2://${google_sql_user.mlflow.name}@/${google_sql_database.mlflow.name}?host=/cloudsql/${google_sql_database_instance.mlflow.connection_name}"
      }

      env {
        name = "PGPASSWORD"
        value_source {
          secret_key_ref {
            secret = google_secret_manager_secret.mlflow_db_password.secret_id
            # A pinned version, not "latest": a rotation changes this value,
            # so Terraform rolls out a revision that reads the new password.
            version = google_secret_manager_secret_version.mlflow_db_password.version
          }
        }
      }

      env {
        name  = "MLFLOW_ARTIFACTS_DESTINATION"
        value = "gs://${google_storage_bucket.mlflow.name}"
      }

      # MLflow 3's Host-header check: requests for any other host are refused.
      env {
        name  = "MLFLOW_SERVER_ALLOWED_HOSTS"
        value = local.mlflow_host
      }

      env {
        name  = "MLFLOW_DISABLE_TELEMETRY"
        value = "true"
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "2Gi"
        }
        cpu_idle = true
      }
    }
  }

  depends_on = [
    google_secret_manager_secret_iam_member.mlflow_db_password,
    google_storage_bucket_iam_member.mlflow,
  ]

  lifecycle {
    precondition {
      condition     = length("${local.mlflow_name}-${var.projects.shared.number}") <= 63
      error_message = "The deterministic URL needs a DNS label of at most 63 characters."
    }
  }
}

# Cloud Run IAM in front of MLflow: the reader (pull requests) and the trainer
# (main) present ID tokens whose audience is the service URL. Known gap,
# stated in the pipeline README §4: invoker is all-or-nothing, so the
# reader's token could also write to MLflow.
resource "google_cloud_run_v2_service_iam_member" "mlflow_invoker" {
  for_each = toset([local.sa.reader, local.sa.trainer])

  name     = google_cloud_run_v2_service.mlflow.name
  location = google_cloud_run_v2_service.mlflow.location
  role     = "roles/run.invoker"
  member   = "serviceAccount:${each.value}"
}
