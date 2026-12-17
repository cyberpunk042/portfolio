output "apply_role_arns" {
  description = "Terraform apply role per scope (also set as TF_APPLY_ROLE_ARN on each infra-<scope> environment)."
  value       = { for scope, role in module.apply_role : scope => role.arn }
}

output "boundary_arn" {
  description = "Platform permissions boundary; every role created by the other roots carries it."
  value       = aws_iam_policy.boundary.arn
}

output "oidc_provider_arn" {
  description = "GitHub Actions OIDC provider of the account."
  value       = aws_iam_openid_connect_provider.github.arn
}

output "plan_role_arn" {
  description = "Terraform plan role for pull requests."
  value       = module.plan_role.arn
}

output "state_kms_key_arn" {
  description = "Key encrypting the state bucket."
  value       = aws_kms_key.state.arn
}
