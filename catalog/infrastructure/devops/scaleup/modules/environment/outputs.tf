output "cluster_name" {
  description = "EKS cluster (EKS_CLUSTER); the cluster root connects to it by this name."
  value       = module.eks.name
}

output "deploy_role_arn" {
  description = "Deploy role (AWS_DEPLOY_ROLE_ARN)."
  value       = module.deploy_role.arn
}

output "github_variables" {
  description = "Variables set on the GitHub environment: the deploy job's contract."
  value       = { for k, v in github_actions_environment_variable.this : k => v.value }
}

output "vpc_id" {
  description = "VPC of the environment."
  value       = module.network.vpc_id
}
