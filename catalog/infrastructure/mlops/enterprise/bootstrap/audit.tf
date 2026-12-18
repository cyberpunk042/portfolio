# -----------------------------------------------------------------------------
# Data Access audit logs: who read or wrote which object or secret, and who
# used which key. Admin Activity logs (configuration and IAM changes) are
# always on and cannot be disabled. Google recommends these over per-bucket
# usage logs, which are delivered hourly with no guarantee of completeness.
#
# Here, not in a CI root: they change projects' IAM policies, which no CI
# identity may do. Each resource is authoritative for one service's audit
# configuration in one project.
#
#   security  Cloud Storage (every state)       Cloud KMS (every use of a key)
#   ml        Cloud Storage (data, models, samples)
#   training  Secret Manager (the runner App key)
#   serving   Secret Manager (the runner App key)
#
# Cost: Data Access logs are billed by volume beyond Cloud Logging's free
# allotment. Cloud KMS logs every decryption the service agents make, which
# is the largest of these.
# -----------------------------------------------------------------------------
locals {
  audited = {
    "security/storage"       = { project = var.projects.security, service = "storage.googleapis.com" }
    "security/cloudkms"      = { project = var.projects.security, service = "cloudkms.googleapis.com" }
    "ml/storage"             = { project = var.projects.ml, service = "storage.googleapis.com" }
    "training/secretmanager" = { project = var.projects.training, service = "secretmanager.googleapis.com" }
    "serving/secretmanager"  = { project = var.projects.serving, service = "secretmanager.googleapis.com" }
  }
}

resource "google_project_iam_audit_config" "data_access" {
  for_each = local.audited

  project = each.value.project
  service = each.value.service

  # Reads of configuration and metadata, such as a bucket's IAM policy.
  audit_log_config {
    log_type = "ADMIN_READ"
  }

  # Reads and writes of the data itself: objects, secret versions, key use.
  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
