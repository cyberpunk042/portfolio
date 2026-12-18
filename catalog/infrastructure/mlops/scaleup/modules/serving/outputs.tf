output "environment_variables" {
  description = "The variables of the ML repository's GitHub environment (pipeline README §5.2)."
  value       = local.environment_variables
}

output "service_url" {
  description = "HTTPS URL of the service."
  value       = google_cloud_run_v2_service.this.uri
}

output "prediction_table" {
  description = "Where this environment's prediction log lands."
  value       = "${var.project_id}.${google_bigquery_dataset.predictions.dataset_id}.run_googleapis_com_stdout"
}

output "github_environment_reviewers" {
  description = "The GitHub environment's reviewer blocks (empty when it has none)."
  value       = github_repository_environment.this.reviewers
}
