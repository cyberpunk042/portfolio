output "ml_repository_variables" {
  description = "The ML repository's variables, as set by this root (pipeline README §5.1, same names)."
  value       = local.ml_variables
}

output "mlflow_url" {
  description = "MLflow's URL: the tracking URI and the audience of CI's ID tokens."
  value       = local.mlflow_url
}

output "data_platform_grants" {
  description = "Grants to ask the data platform for on its export bucket: `dvc update` re-imports from it (pipeline README §6 step 2). That bucket is not this stack's to manage."
  value = {
    "roles/storage.objectViewer" = ["serviceAccount:${local.sa.reader}", "serviceAccount:${local.sa.trainer}"]
  }
}
