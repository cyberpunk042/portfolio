output "plan_role_arn" {
  description = "Role assumed by plans, on pull requests and on main (also the repository variable TF_PLAN_ROLE_ARN)."
  value       = aws_iam_role.terraform["plan"].arn
}

output "apply_role_arns" {
  description = "Apply role per scope (also TF_APPLY_ROLE_ARN on each infra-<scope> environment)."
  value       = { for scope in local.scopes : scope => aws_iam_role.terraform[scope].arn }
}

output "state_key_arn" {
  description = "KMS key encrypting every state file in the bucket."
  value       = aws_kms_key.state.arn
}
