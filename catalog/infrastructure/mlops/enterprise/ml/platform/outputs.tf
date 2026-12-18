output "mlflow_url" {
  description = "MLflow's URL: the tracking URI and the audience of CI's ID tokens (ml/github publishes it)."
  value       = local.mlflow_url
}

output "buckets" {
  description = "Bucket names: DVC remote, MLflow artifacts, inference samples."
  value       = { for k, b in google_storage_bucket.this : k => b.name }
}

output "registry" {
  description = "Artifact Registry repositories: serving images and the GHCR cache."
  value = {
    models = "${local.region}-docker.pkg.dev/${local.ml}/${google_artifact_registry_repository.models.repository_id}"
    ghcr   = "${local.region}-docker.pkg.dev/${local.ml}/${google_artifact_registry_repository.ghcr.repository_id}"
  }
}

output "data_platform_grants" {
  description = "Grants to ask the data platform for on its export bucket: `dvc update` re-imports from it. That bucket is not this stack's to manage."
  value = {
    "roles/storage.objectViewer" = ["serviceAccount:${local.sa.reader}", "serviceAccount:${local.sa.trainer}"]
  }
}
