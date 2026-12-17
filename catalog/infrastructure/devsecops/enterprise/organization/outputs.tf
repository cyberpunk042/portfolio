output "policy_ids" {
  description = "Every guardrail policy, attached to the policy targets (the organisation root by default)."
  value       = { for name, policy in aws_organizations_policy.this : name => policy.id }
}
