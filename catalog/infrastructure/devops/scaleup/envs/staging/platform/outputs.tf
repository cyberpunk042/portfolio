output "cluster_name" {
  description = "EKS cluster (EKS_CLUSTER)."
  value       = module.environment.cluster_name
}

output "github_variables" {
  description = "Variables set on the application repository's environment."
  value       = module.environment.github_variables
}
