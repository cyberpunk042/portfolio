# -----------------------------------------------------------------------------
# Who read or wrote which object, in every bucket of the shared project (the
# state, the DVC remote, MLflow's artifacts): Cloud Audit Logs, Data Access,
# for Cloud Storage. Google recommends these over per-bucket usage logs, which
# are delivered hourly with no guarantee of completeness and mainly serve
# buckets open to allUsers (none here: public access prevention everywhere).
# Admin Activity logs (bucket and IAM changes) are always on and cannot be
# disabled.
#
# Here, not in global/: it changes the project's IAM policy, which no CI
# identity may do. It is authoritative for the storage service's audit
# configuration in the shared project.
#
# Cost: Data Access logs are billed by volume beyond Cloud Logging's free
# allotment. Here that is DVC pushes and pulls, model uploads and downloads
# through MLflow, and state reads and writes.
# -----------------------------------------------------------------------------
resource "google_project_iam_audit_config" "storage" {
  project = var.projects.shared
  service = "storage.googleapis.com"

  # Reads of configuration and metadata, such as a bucket's IAM policy.
  audit_log_config {
    log_type = "ADMIN_READ"
  }

  # Object reads and writes.
  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
