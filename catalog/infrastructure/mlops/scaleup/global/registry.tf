# -----------------------------------------------------------------------------
# Serving images. The pipeline's build job pushes one image per registered
# model version (tag model-v<version>, deployed by digest), and both
# environments deploy that same digest.
# -----------------------------------------------------------------------------
resource "google_artifact_registry_repository" "models" {
  #checkov:skip=CKV_GCP_84:Encrypted at rest with Google-managed keys. Customer-managed keys (Cloud KMS) are the Enterprise tier, with key rotation and separation of duties to go with them.
  repository_id = var.registry_id
  location      = var.region
  format        = "DOCKER"
  description   = "Serving images, one per registered model version; the model is inside."

  docker_config {
    immutable_tags = true
  }

  # Keep enough history to roll back several releases; KEEP wins over DELETE.
  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = 30
    }
  }

  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "${14 * 86400}s"
    }
  }
}

resource "google_artifact_registry_repository_iam_member" "builder_push" {
  repository = google_artifact_registry_repository.models.name
  location   = google_artifact_registry_repository.models.location
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${local.sa.builder}"
}

# Deploying an image from another project takes Artifact Registry Reader for
# both the deploying identity and the target project's Cloud Run service
# agent (Cloud Run: "Deploy images from other Google Cloud projects").
resource "google_artifact_registry_repository_iam_member" "deploy_pull" {
  for_each = merge(
    { for env, email in local.sa.deploy : "deploy-${env}" => "serviceAccount:${email}" },
    { for agent in local.run_agents : agent => agent },
  )

  repository = google_artifact_registry_repository.models.name
  location   = google_artifact_registry_repository.models.location
  role       = "roles/artifactregistry.reader"
  member     = each.value
}

# MLflow's image comes from GHCR through a remote repository, which Google
# recommends over pulling from GHCR directly for availability, and which
# keeps a copy of exactly the digest in use.
resource "google_artifact_registry_repository" "ghcr" {
  #checkov:skip=CKV_GCP_84:Encrypted at rest with Google-managed keys. Customer-managed keys (Cloud KMS) are the Enterprise tier, with key rotation and separation of duties to go with them.
  repository_id = "ghcr"
  location      = var.region
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  description   = "Pull-through cache of ghcr.io (MLflow's image)."

  remote_repository_config {
    description = "GitHub Container Registry"

    docker_repository {
      custom_repository {
        uri = "https://ghcr.io"
      }
    }
  }
}
