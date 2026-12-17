output "build_role_arn" {
  description = "Build role (AWS_BUILD_ROLE_ARN)."
  value       = module.build_role.arn
}

output "ecr_repository_url" {
  description = "Image repository (ECR_REGISTRY/ECR_REPOSITORY)."
  value       = aws_ecr_repository.app.repository_url
}

output "github_variables" {
  description = "Repository variables set on the application repository: the pipeline's repository-level contract."
  value       = { for k, v in github_actions_variable.app : k => v.value }
}
