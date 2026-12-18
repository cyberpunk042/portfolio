# The bucket that holds every state file of this repository, bootstrap's
# own included. The first apply keeps bootstrap's state on the
# administrator's disk (backend_override.tf, README §6.1), creates the key
# and this bucket, and then the state is migrated into it: no state object
# is ever written without the tfstate key.

resource "google_storage_bucket" "state" {
  #checkov:skip=CKV_GCP_62:Access to this bucket is recorded by Cloud Audit Logs (Data Access for Cloud Storage), which audit.tf enables for the security project; Google recommends them over usage-log buckets.
  project  = var.projects.security
  name     = var.state_bucket
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Every state object is encrypted with the tfstate key.
  encryption {
    default_kms_key_name = google_kms_crypto_key.this["tfstate"].id
  }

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

  # The Cloud Storage agent must be able to use the key before the bucket
  # names it.
  depends_on = [google_kms_crypto_key_iam_member.agents]

  lifecycle {
    prevent_destroy = true
  }
}
