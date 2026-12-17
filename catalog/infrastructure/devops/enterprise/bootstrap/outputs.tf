output "github_connection_arns" {
  description = "The GitHub connection of each workload account. Created PENDING: complete each handshake in the console (README §6.3)."
  value = {
    staging    = module.staging_account.github_connection_arn
    production = module.production_account.github_connection_arn
  }
}

output "hub_apply_role_arns" {
  description = "Hub apply role per scope (also HUB_APPLY_ROLE_ARN on each infra-<scope> environment)."
  value       = { for scope, role in module.hub_apply : scope => role.arn }
}

output "hub_plan_role_arn" {
  description = "Hub plan role: pull requests, main, drift detection."
  value       = module.hub_plan.arn
}

output "oidc_provider_arn" {
  description = "GitHub Actions OIDC provider (shared-services account only)."
  value       = aws_iam_openid_connect_provider.github.arn
}
