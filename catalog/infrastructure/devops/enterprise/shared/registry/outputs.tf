output "build_role_arn" {
  description = "Build role (AWS_BUILD_ROLE_ARN of the application repository, set by shared/github)."
  value       = module.build_role.arn
}

output "repository_urls" {
  description = "Image repository per service."
  value       = { for name, r in aws_ecr_repository.service : name => r.repository_url }
}
