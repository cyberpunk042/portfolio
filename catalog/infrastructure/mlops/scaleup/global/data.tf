# -----------------------------------------------------------------------------
# The DVC remote: every version of the training data the pipeline has used,
# content-addressed. A registered model's lineage points into this bucket
# (pipeline README §3.3), so losing an object breaks reproducibility.
# -----------------------------------------------------------------------------

# Google-managed encryption; the Enterprise tier uses CMEK.
# No usage-log bucket (GCP-0077): Cloud Audit Logs record every read and
# write here (bootstrap/audit.tf), which Google recommends "in most cases"
# over usage logs (cloud.google.com/storage/docs/access-logs).
#trivy:ignore:GCP-0066
#trivy:ignore:GCP-0077
resource "google_storage_bucket" "dvc" {
  #checkov:skip=CKV_GCP_62:Access to this bucket is recorded by Cloud Audit Logs (Data Access for Cloud Storage), which bootstrap/audit.tf enables for the shared project; Google recommends them over usage-log buckets.
  name     = local.dvc_bucket
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Terraform refuses to delete it, and so does Google while it holds data.
  force_destroy = false

  # DVC writes each file once, under its content hash; versioning keeps a
  # deleted or overwritten object recoverable all the same.
  versioning {
    enabled = true
  }

  # Seven days to notice and undo a deletion, beyond versioning.
  soft_delete_policy {
    retention_duration_seconds = 7 * 86400
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Pull requests read the data; only main writes it, and only by adding:
# objectCreator + objectViewer cannot delete or replace an object, so the
# trainer can push a new data version but never rewrite an old one.
resource "google_storage_bucket_iam_member" "dvc" {
  for_each = {
    "reader/objectViewer"   = { member = local.sa.reader, role = "roles/storage.objectViewer" }
    "trainer/objectViewer"  = { member = local.sa.trainer, role = "roles/storage.objectViewer" }
    "trainer/objectCreator" = { member = local.sa.trainer, role = "roles/storage.objectCreator" }
  }

  bucket = google_storage_bucket.dvc.name
  role   = each.value.role
  member = "serviceAccount:${each.value.member}"
}
