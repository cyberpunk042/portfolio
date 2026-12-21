# The environment's prediction log, as in the Startup tier
# (../../../startup/infra/logs.tf): one JSON line per prediction, routed to a
# partitioned dataset with a retention limit. Staging's log is what the
# pipeline's smoke tests and reviewers produced; production's is the record.
locals {
  dataset_id = "${replace(var.service_name, "-", "_")}_predictions"
  sink_name  = "${var.service_name}-predictions"
}

resource "google_bigquery_dataset" "predictions" {
  #checkov:skip=CKV_GCP_81:Encrypted at rest with Google-managed keys. Customer-managed keys (Cloud KMS) are the Enterprise tier, with key rotation and separation of duties to go with them.
  project       = var.project_id
  dataset_id    = local.dataset_id
  friendly_name = "${var.service_name} predictions"
  description   = "Prediction log of the ${var.service_name} Cloud Run service (${var.environment}), routed by the ${local.sink_name} log sink. Partitioned by day; partitions expire after ${var.prediction_retention_days} days."
  location      = var.region

  default_partition_expiration_ms = var.prediction_retention_days * 86400000
  delete_contents_on_destroy      = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_logging_project_sink" "predictions" {
  project     = var.project_id
  name        = local.sink_name
  description = "Prediction log lines of ${var.service_name} to BigQuery."
  destination = "bigquery.googleapis.com/projects/${var.project_id}/datasets/${google_bigquery_dataset.predictions.dataset_id}"

  # One schema per table: only this service's prediction lines.
  filter = join(" AND ", [
    "resource.type=\"cloud_run_revision\"",
    "resource.labels.service_name=\"${var.service_name}\"",
    "logName=\"projects/${var.project_id}/logs/run.googleapis.com%2Fstdout\"",
    "jsonPayload.event=\"prediction\"",
  ])

  bigquery_options {
    use_partitioned_tables = true
  }

  # The project's Cloud Logging service agent, created by bootstrap.
  # Required with bigquery_options.
  unique_writer_identity = true
}

resource "google_bigquery_dataset_iam_member" "sink_writer" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.predictions.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = google_logging_project_sink.predictions.writer_identity
}
