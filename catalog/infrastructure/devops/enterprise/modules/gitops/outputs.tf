output "namespaces" {
  description = "Application namespaces, by service."
  value       = local.namespaces
}

output "repository_url" {
  description = "The GitOps repository as Argo CD addresses it (through CodeConnections)."
  value       = local.repository_url
}
