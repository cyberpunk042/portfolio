output "plan_role_arn" {
  description = "Role assumed by plans, on pull requests and on main (also the repository variable TF_PLAN_ROLE_ARN)."
  value       = aws_iam_role.security["plan"].arn
}

output "apply_role_arns" {
  description = "Apply role per scope (also TF_APPLY_ROLE_ARN on each infra-<scope> environment)."
  value       = { for scope in local.scopes : scope => aws_iam_role.security["apply-${scope}"].arn }
}

output "log_archive_role_arns" {
  description = "Roles of the log-archive account, assumed from the security account's plan and apply-log-archive roles only."
  value       = { for key, role in aws_iam_role.log_archive : key => role.arn }
}

output "state_key_arn" {
  description = "KMS key encrypting every state file in the bucket."
  value       = aws_kms_key.state.arn
}

output "names" {
  description = "Names every other root relies on; the apply roles are scoped to them."
  value       = local.names
}
