# -----------------------------------------------------------------------------
# MLflow: tracking server and model registry.
#
#   CI ──ID token (audience = URL)──▶ Cloud Run IAM ──▶ MLflow
#                                                         │ localhost:5432
#                                                  Auth Proxy sidecar
#                                                         │ private IP, IAM login
#                                                         ▼
#                                     Cloud SQL (HA, CMEK, no public IP)
#
# No password exists anywhere: CI presents a Google ID token to Cloud Run,
# and MLflow logs in to PostgreSQL as its own service account (IAM database
# authentication), through the Auth Proxy, which fetches the token.
# -----------------------------------------------------------------------------
resource "google_sql_database_instance" "mlflow" {
  #checkov:skip=CKV_GCP_79:POSTGRES_17 is deliberate: a version Cloud SQL supports for years, not the newest major the day it ships.
  name                = "mlflow"
  database_version    = "POSTGRES_17"
  region              = local.region
  encryption_key_name = local.key["ml-database"]

  # Terraform refuses to destroy it, and so does the Cloud SQL API.
  deletion_protection = true

  settings {
    tier                        = var.mlflow_db_tier
    edition                     = "ENTERPRISE"
    availability_type           = "REGIONAL" # a standby in another zone, automatic failover
    deletion_protection_enabled = true
    disk_type                   = "PD_SSD"
    disk_autoresize             = true

    # The registry is the record of which model is in production: daily
    # backups, 30 kept, and point-in-time recovery within the last week.
    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 30
      }
    }

    # Private IP only, in the ml VPC. Connector enforcement refuses every
    # connection that does not come through a Cloud SQL connector (here the
    # Auth Proxy), which checks IAM before PostgreSQL sees anything.
    ip_configuration {
      ipv4_enabled    = false
      private_network = module.network.network.id
      ssl_mode        = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }

    connector_enforcement = "REQUIRED"

    maintenance_window {
      day          = 7 # Sunday
      hour         = 4
      update_track = "stable"
    }

    # IAM database authentication, then the PostgreSQL logging the CIS
    # benchmark asks for. Written out flag by flag (not a dynamic block) so
    # a reviewer and the scanners read the same thing.
    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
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

  depends_on = [google_service_networking_connection.services]
}

resource "google_sql_database" "mlflow" {
  name     = "mlflow"
  instance = google_sql_database_instance.mlflow.name
}

# MLflow's database user is its service account. cloudsqlsuperuser is the
# one role Cloud SQL lets the API assign; it lets MLflow create its schema
# in the `mlflow` database on first start and migrate it on upgrades. The
# instance holds nothing else. A narrower grant needs SQL run inside the
# database, which this stack does not do (README §8).
resource "google_sql_user" "mlflow" {
  name           = local.mlflow_db_user
  instance       = google_sql_database_instance.mlflow.name
  type           = "CLOUD_IAM_SERVICE_ACCOUNT"
  database_roles = ["cloudsqlsuperuser"]

  lifecycle {
    precondition {
      condition     = length(local.mlflow_db_user) <= 63
      error_message = "PostgreSQL user names are at most 63 characters: shorten the ml project ID."
    }
  }
}

resource "google_cloud_run_v2_service" "mlflow" {
  name     = local.mlflow_name
  location = local.region

  # Reached from GitHub-hosted runners too (quality, drift), so not
  # internal-only; IAM decides who gets through (no allUsers binding exists,
  # and invoker IAM is enforced).
  ingress              = "INGRESS_TRAFFIC_ALL"
  invoker_iam_disabled = false
  deletion_protection  = true

  template {
    service_account = local.sa.mlflow
    timeout         = "300s" # model uploads and downloads pass through the server

    scaling {
      min_instance_count = 1 # the registry answers the release workflow without a cold start
      max_instance_count = 4
    }

    # Direct VPC egress: instances take addresses in the ml subnet and reach
    # the database's private IP. Everything else (Cloud Storage, the SQL
    # Admin API) goes directly to Google APIs.
    vpc_access {
      egress = "PRIVATE_RANGES_ONLY"
      network_interfaces {
        network    = module.network.network.id
        subnetwork = module.network.subnetwork.id
      }
    }

    containers {
      name    = "mlflow"
      image   = "${local.region}-docker.pkg.dev/${local.ml}/${google_artifact_registry_repository.ghcr.repository_id}/${var.mlflow_image.path}:${var.mlflow_image.tag}@${var.mlflow_image.digest}"
      command = ["mlflow"]
      args    = ["server", "--host", "0.0.0.0", "--port", "8080"]

      # Start once the proxy is ready to connect.
      depends_on = ["cloud-sql-proxy"]

      ports {
        container_port = 8080
      }

      # No password: the user is the service account; the proxy logs in.
      env {
        name  = "MLFLOW_BACKEND_STORE_URI"
        value = "postgresql+psycopg2://${urlencode(local.mlflow_db_user)}@127.0.0.1:5432/${google_sql_database.mlflow.name}"
      }

      env {
        name  = "MLFLOW_ARTIFACTS_DESTINATION"
        value = "gs://${google_storage_bucket.this["mlflow"].name}"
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

      resources {
        limits = {
          cpu    = "2"
          memory = "4Gi"
        }
        cpu_idle = true
      }
    }

    # Cloud SQL Auth Proxy: private IP, automatic IAM login as the service
    # account, listening on localhost only. Cloud Run's built-in Cloud SQL
    # connection cannot take these flags, hence the sidecar.
    containers {
      name  = "cloud-sql-proxy"
      image = var.sql_proxy_image
      args = [
        "--private-ip",
        "--auto-iam-authn",
        "--structured-logs",
        "--address=127.0.0.1",
        "--port=5432",
        "--health-check",
        "--http-address=0.0.0.0",
        "--http-port=9090",
        google_sql_database_instance.mlflow.connection_name,
      ]

      startup_probe {
        http_get {
          path = "/startup"
          port = 9090
        }
        period_seconds    = 2
        failure_threshold = 30
      }

      liveness_probe {
        http_get {
          path = "/liveness"
          port = 9090
        }
        period_seconds = 30
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true
      }
    }
  }

  depends_on = [
    google_sql_user.mlflow,
    google_storage_bucket_iam_member.this,
  ]

  lifecycle {
    precondition {
      condition     = length("${local.mlflow_name}-${var.projects.ml.number}") <= 63
      error_message = "The deterministic URL needs a DNS label of at most 63 characters."
    }
  }
}

# Cloud Run IAM in front of MLflow: the reader (pull requests, build, drift)
# and the trainer (main) present ID tokens whose audience is the service
# URL. Known gap, stated in the pipeline README §4: invoker is
# all-or-nothing, so the reader's token could also write to MLflow.
resource "google_cloud_run_v2_service_iam_member" "mlflow_invoker" {
  for_each = toset([local.sa.reader, local.sa.trainer])

  name     = google_cloud_run_v2_service.mlflow.name
  location = google_cloud_run_v2_service.mlflow.location
  role     = "roles/run.invoker"
  member   = "serviceAccount:${each.value}"
}
