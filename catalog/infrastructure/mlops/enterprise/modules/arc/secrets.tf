# -----------------------------------------------------------------------------
# The controller's GitHub App credentials: Secret Manager → Kubernetes Secret.
#
#   Secret Manager (CMEK, this region)        ← administrator adds the key
#        │ SecretProviderClass + SecretSync       (gcloud, README §6.3)
#        ▼
#   Secret arc-github-app in the runner namespace ← read by the controller
#
# Terraform creates the secrets and writes the two identifiers; the private
# key is never in a variable, a plan or a state. Google recommends mounting
# secrets as files where software supports it; ARC reads a Kubernetes Secret
# only, hence synchronisation. A new key version reaches the cluster within
# the cluster's rotation interval.
# -----------------------------------------------------------------------------
resource "google_secret_manager_secret" "app" {
  for_each = local.app_secrets

  project   = var.project.id
  secret_id = each.value

  replication {
    user_managed {
      replicas {
        location = var.region
        customer_managed_encryption {
          kms_key_name = var.kms_key
        }
      }
    }
  }

  deletion_protection = true
}

# Identifiers, not secrets: they are in the App's settings page. Stored as
# versions so that one Kubernetes Secret holds everything ARC expects.
resource "google_secret_manager_secret_version" "identifiers" {
  for_each = {
    github_app_id              = var.github_app.id
    github_app_installation_id = var.github_app.installation_id
  }

  secret      = google_secret_manager_secret.app[each.key].id
  secret_data = each.value
}

resource "google_secret_manager_secret_iam_member" "sync" {
  for_each = local.app_secrets

  project   = var.project.id
  secret_id = google_secret_manager_secret.app[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = local.secret_sync_principal
}

resource "kubernetes_service_account_v1" "secret_sync" {
  metadata {
    name      = local.secret_sync_sa
    namespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
  }

  automount_service_account_token = false
}

resource "kubernetes_manifest" "secret_provider_class" {
  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"
    metadata = {
      name      = local.github_secret
      namespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
    }
    spec = {
      provider = "gke"
      parameters = {
        secrets = yamlencode([
          for key, secret in google_secret_manager_secret.app : {
            resourceName = "${secret.id}/versions/latest"
            path         = key
          }
        ])
      }
    }
  }
}

resource "kubernetes_manifest" "secret_sync" {
  manifest = {
    apiVersion = "secret-sync.gke.io/v1"
    kind       = "SecretSync"
    metadata = {
      name      = local.github_secret # the Kubernetes Secret it creates
      namespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
    }
    spec = {
      serviceAccountName      = kubernetes_service_account_v1.secret_sync.metadata[0].name
      secretProviderClassName = kubernetes_manifest.secret_provider_class.manifest.metadata.name
      secretObject = {
        type = "Opaque"
        data = [for key in keys(local.app_secrets) : { sourcePath = key, targetKey = key }]
      }
    }
  }

  depends_on = [google_secret_manager_secret_iam_member.sync]
}
