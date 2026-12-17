output "argocd_capability_arn" {
  description = "Argo CD capability."
  value       = module.environment.argocd_capability_arn
}

output "cluster_arn" {
  description = "Cluster ARN."
  value       = module.environment.cluster_arn
}

output "runner_label_prefix" {
  description = "runs-on prefix of the in-VPC runner."
  value       = module.environment.runner_label_prefix
}
