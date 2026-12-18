# -----------------------------------------------------------------------------
# Images. `models`: one serving image per registered model version (pushed by
# ml-builder, deployed by digest through GitOps). `ghcr`: a pull-through copy
# of the GHCR images this stack runs (MLflow, the runner controller and the
# runners), so every node and service pulls from inside Google Cloud.
# Both encrypted with the ml-artifacts key.
# -----------------------------------------------------------------------------
resource "google_artifact_registry_repository" "models" {
  repository_id = "models"
  location      = local.region
  format        = "DOCKER"
  description   = "Serving images, one per registered model version; the model is inside."
  kms_key_name  = local.key["ml-artifacts"]

  docker_config {
    immutable_tags = true
  }

  # Keep enough history to roll back several releases; KEEP wins over DELETE.
  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = 50
    }
  }

  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "${30 * 86400}s"
    }
  }
}

resource "google_artifact_registry_repository" "ghcr" {
  repository_id = "ghcr"
  location      = local.region
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  description   = "Pull-through cache of ghcr.io: MLflow, Actions Runner Controller, actions-runner."
  kms_key_name  = local.key["ml-artifacts"]

  remote_repository_config {
    description = "GitHub Container Registry"

    docker_repository {
      custom_repository {
        uri = "https://ghcr.io"
      }
    }
  }
}

resource "google_artifact_registry_repository_iam_member" "models" {
  for_each = {
    "builder/writer"       = { role = "roles/artifactregistry.writer", member = "serviceAccount:${local.sa.builder}" }
    "serving-nodes/reader" = { role = "roles/artifactregistry.reader", member = "serviceAccount:${local.sa.nodes.serving}" }
  }

  repository = google_artifact_registry_repository.models.name
  location   = google_artifact_registry_repository.models.location
  role       = each.value.role
  member     = each.value.member
}

# Both clusters pull the runner images through the cache. Reading a remote
# repository can fetch a new upstream image into it, which is why the
# images are pinned by digest where they are used.
resource "google_artifact_registry_repository_iam_member" "ghcr" {
  for_each = local.sa.nodes

  repository = google_artifact_registry_repository.ghcr.name
  location   = google_artifact_registry_repository.ghcr.location
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${each.value}"
}
