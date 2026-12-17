output "apply_role_arn" {
  description = "terraform-apply of this account."
  value       = aws_iam_role.apply.arn
}

output "boundary_arn" {
  description = "Platform permissions boundary of this account."
  value       = aws_iam_policy.boundary.arn
}

output "github_connection_arn" {
  description = "The GitHub connection awaiting its handshake, or null."
  value       = one(aws_codeconnections_connection.github[*].arn)
}

output "plan_role_arn" {
  description = "terraform-plan of this account."
  value       = aws_iam_role.plan.arn
}

output "state_kms_key_arn" {
  description = "Key encrypting the state bucket."
  value       = aws_kms_key.state.arn
}

output "trust_policy_apply" {
  description = "Trust policy of terraform-apply (for the calling root's tests)."
  value       = local.trust_policies.apply
}
