output "runner_service_account" {
  description = "Namespace and name of the runner Pods' Kubernetes service account: the subject of any RBAC the calling root grants to jobs."
  value = {
    namespace = kubernetes_service_account_v1.runner.metadata[0].namespace
    name      = kubernetes_service_account_v1.runner.metadata[0].name
  }
}

output "private_key_secret" {
  description = "Secret Manager secret the administrator adds the App's private key to (README §6.3)."
  value       = google_secret_manager_secret.app["github_app_private_key"].id
}

output "namespaces" {
  description = "Controller and runner namespaces."
  value       = { for k, ns in kubernetes_namespace_v1.this : k => ns.metadata[0].name }
}
