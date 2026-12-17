output "namespaces" {
  description = "Application namespaces, by service."
  value       = module.gitops.namespaces
}

output "repository_url" {
  description = "The GitOps repository as Argo CD addresses it."
  value       = module.gitops.repository_url
}
