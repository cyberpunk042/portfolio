# -----------------------------------------------------------------------------
# Buckets, all under the ml-artifacts key, versioned, never public.
#
#   dvc        every training data version, content-addressed. A registered
#              model's lineage points into it: data is added, never rewritten.
#   mlflow     MLflow's artifacts and registered models; only MLflow reaches it.
#   inference  one CSV of production request features per day (the KServe
#              request logger's export), which the drift check reads.
# -----------------------------------------------------------------------------
# No usage-log bucket (GCP-0077): Cloud Audit Logs record every read and
# write here (bootstrap/audit.tf), which Google recommends "in most cases"
# over usage logs (cloud.google.com/storage/docs/access-logs).
#trivy:ignore:GCP-0077
resource "google_storage_bucket" "this" {
  #checkov:skip=CKV_GCP_62:Access to these buckets is recorded by Cloud Audit Logs (Data Access for Cloud Storage), which bootstrap/audit.tf enables for the ml project; Google recommends them over usage-log buckets.
  for_each = local.bucket

  name     = each.value
  location = local.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  encryption {
    default_kms_key_name = local.key["ml-artifacts"]
  }

  versioning {
    enabled = true
  }

  # Seven days to notice and undo a deletion, beyond versioning.
  soft_delete_policy {
    retention_duration_seconds = 7 * 86400
  }

  # Inference samples age out; data and models do not.
  dynamic "lifecycle_rule" {
    for_each = each.key == "inference" ? [var.inference_sample_retention_days] : []
    content {
      condition {
        age = lifecycle_rule.value
      }
      action {
        type = "Delete"
      }
    }
  }

  # Replaced objects are kept a month, then removed (all buckets).
  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 30
      with_state                 = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Who reads and writes which bucket. Creators can add but never delete or
# replace an object (objectCreator + objectViewer), so a writer cannot
# rewrite history.
locals {
  bucket_grants = {
    "dvc/reader/objectViewer"          = { bucket = "dvc", role = "roles/storage.objectViewer", member = "serviceAccount:${local.sa.reader}" }
    "dvc/trainer/objectViewer"         = { bucket = "dvc", role = "roles/storage.objectViewer", member = "serviceAccount:${local.sa.trainer}" }
    "dvc/trainer/objectCreator"        = { bucket = "dvc", role = "roles/storage.objectCreator", member = "serviceAccount:${local.sa.trainer}" }
    "mlflow/mlflow/objectUser"         = { bucket = "mlflow", role = "roles/storage.objectUser", member = "serviceAccount:${local.sa.mlflow}" }
    "inference/reader/objectViewer"    = { bucket = "inference", role = "roles/storage.objectViewer", member = "serviceAccount:${local.sa.reader}" }
    "inference/exporter/objectCreator" = { bucket = "inference", role = "roles/storage.objectCreator", member = local.inference_exporter }
  }
}

resource "google_storage_bucket_iam_member" "this" {
  for_each = local.bucket_grants

  bucket = google_storage_bucket.this[each.value.bucket].name
  role   = each.value.role
  member = each.value.member
}
