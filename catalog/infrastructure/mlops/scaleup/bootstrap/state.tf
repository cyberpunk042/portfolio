# The bucket that holds every state file of this repository: created by hand
# once (README §6.1) because Terraform needs it before it can run, then
# adopted here on the first apply.
import {
  to = google_storage_bucket.state
  id = "${var.projects.shared}/${var.state_bucket}"
}

# Accepted: Google-managed encryption (AES-256 at rest). No secret reaches
# the state in this stack (the MLflow password is write-only, global/main.tf), and
# a customer-managed key is one more thing whose loss makes every state
# unreadable. The Enterprise tier uses CMEK.
#trivy:ignore:GCP-0066
resource "google_storage_bucket" "state" {
  #checkov:skip=CKV_GCP_62:Access to this bucket is recorded by Cloud Audit Logs (Data Access for Cloud Storage), which bootstrap/audit.tf enables for the shared project; Google recommends them over usage-log buckets.
  project  = var.projects.shared
  name     = var.state_bucket
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  deletion_policy             = "PREVENT"

  # Every state write is a new generation: a bad apply is rolled back by
  # restoring the previous one.
  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 50
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [google_project_service.this]

  lifecycle {
    prevent_destroy = true
  }
}
