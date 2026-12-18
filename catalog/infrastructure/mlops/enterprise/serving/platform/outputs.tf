output "private_key_secret" {
  description = "Secret Manager secret the administrator adds the serving App's private key to (README §6.3)."
  value       = module.arc.private_key_secret
}

output "namespaces" {
  description = "The model's namespaces, by environment."
  value       = local.namespace
}

output "argocd_namespace" {
  description = "Where the administrator creates Argo CD's repository credential for the GitOps repository (README §6.4)."
  value       = kubernetes_namespace_v1.argocd.metadata[0].name
}
