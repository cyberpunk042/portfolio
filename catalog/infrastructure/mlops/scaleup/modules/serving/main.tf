# -----------------------------------------------------------------------------
# One environment's model service. Terraform owns its shape; the pipeline's
# _deploy.yml owns what runs in it (image, revisions, traffic).
# -----------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "this" {
  project  = var.project_id
  name     = var.service_name
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"

  deletion_protection = true

  template {
    service_account                  = var.runtime_service_account
    max_instance_request_concurrency = 80
    timeout                          = "30s"

    scaling {
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    # Placeholder until the first release: the pipeline's no-traffic deploy
    # needs an existing service.
    containers {
      image = "us-docker.pkg.dev/cloudrun/container/hello"

      resources {
        limits = {
          cpu = "1"
          # _deploy.yml deploys with --memory=1Gi: the same value here, so an
          # apply never shrinks a revision.
          memory = "1Gi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }
    }
  }

  lifecycle {
    ignore_changes = [
      client,
      client_version,
      template[0].containers[0].image,
      template[0].labels,
      template[0].revision,
      traffic,
    ]
  }
}

# Cloud Run Developer on this one service: what Cloud Run documents for
# deploying it, without the project-wide grant the Startup tier needs.
resource "google_cloud_run_v2_service_iam_member" "deployer" {
  project  = var.project_id
  name     = google_cloud_run_v2_service.this.name
  location = google_cloud_run_v2_service.this.location
  role     = "roles/run.developer"
  member   = "serviceAccount:${var.deploy_service_account}"
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  count = var.public ? 1 : 0

  project  = var.project_id
  name     = google_cloud_run_v2_service.this.name
  location = google_cloud_run_v2_service.this.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
