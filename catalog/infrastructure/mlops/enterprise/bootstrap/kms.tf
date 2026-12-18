# -----------------------------------------------------------------------------
# Customer-managed encryption keys (CMEK), one per class of data, in the
# security project. Only this root, applied by an administrator, creates a
# key or decides who may use one: no CI identity holds a Cloud KMS role, so
# none can grant itself a key or destroy one.
#
#   tfstate       every Terraform state                 Cloud Storage agent (security)
#   ml-artifacts  images, DVC data, MLflow artifacts,   Artifact Registry and Cloud
#                 inference samples                     Storage agents (ml)
#   ml-database   MLflow's database and its backups     Cloud SQL agent (ml)
#   training      the training cluster: Secrets in      GKE, Compute Engine and Secret
#                 etcd, node boot disks, its secrets    Manager agents (training)
#   serving       the same, for the serving cluster     the same (serving)
#
# A key is used by Google's service agents, never by a person or a pipeline:
# the encrypter/decrypter role is granted to agents only. Destroying a key's
# versions makes its data unreadable for good ("crypto-shredding"); the one
# key per cluster makes that possible per trust boundary.
# -----------------------------------------------------------------------------
resource "google_kms_key_ring" "this" {
  project  = var.projects.security
  name     = "mlops"
  location = var.region # CMEK keys must be in the location of the data

  depends_on = [google_project_service.this]
}

locals {
  keys = {
    tfstate      = "Terraform state of every root"
    ml-artifacts = "Serving images, DVC data, MLflow artifacts and inference samples"
    ml-database  = "MLflow's Cloud SQL instance and its backups"
    training     = "Training cluster: Kubernetes Secrets, boot disks, Secret Manager"
    serving      = "Serving cluster: Kubernetes Secrets, boot disks, Secret Manager"
  }
}

resource "google_kms_crypto_key" "this" {
  for_each = local.keys

  name     = each.key
  key_ring = google_kms_key_ring.this.id
  purpose  = "ENCRYPT_DECRYPT"
  labels   = { data = each.key }

  # New data is encrypted with a new version every 90 days; older versions
  # stay enabled to decrypt what they encrypted.
  rotation_period = "7776000s"

  # A destroyed version stays recoverable for 30 days.
  destroy_scheduled_duration = "2592000s"

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.kms_protection_level
  }

  deletion_policy = "PREVENT"

  lifecycle {
    prevent_destroy = true
  }
}

# Who may encrypt and decrypt with which key: service agents only.
locals {
  key_users = {
    "tfstate/storage-security" = { key = "tfstate", member = data.google_storage_project_service_account.this["security"].member }
    "ml-artifacts/storage-ml"  = { key = "ml-artifacts", member = data.google_storage_project_service_account.this["ml"].member }
    "ml-artifacts/registry-ml" = { key = "ml-artifacts", member = google_project_service_identity.this["ml/artifactregistry"].member }
    "ml-database/sql-ml"       = { key = "ml-database", member = google_project_service_identity.this["ml/sqladmin"].member }
    "training/gke"             = { key = "training", member = local.gke_agent.training }
    "training/compute"         = { key = "training", member = local.compute_agent.training }
    "training/secretmanager"   = { key = "training", member = google_project_service_identity.this["training/secretmanager"].member }
    "serving/gke"              = { key = "serving", member = local.gke_agent.serving }
    "serving/compute"          = { key = "serving", member = local.compute_agent.serving }
    "serving/secretmanager"    = { key = "serving", member = google_project_service_identity.this["serving/secretmanager"].member }
  }
}

resource "google_kms_crypto_key_iam_member" "agents" {
  for_each = local.key_users

  crypto_key_id = google_kms_crypto_key.this[each.value.key].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = each.value.member

  # The GKE and Compute Engine agents exist once their API is enabled.
  depends_on = [google_project_service.this]
}
