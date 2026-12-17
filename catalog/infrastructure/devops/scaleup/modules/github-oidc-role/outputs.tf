output "arn" {
  description = "Role ARN, for aws-actions/configure-aws-credentials `role-to-assume`."
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Role name."
  value       = aws_iam_role.this.name
}

output "subjects" {
  description = "The exact `sub` values the role trusts."
  value       = local.subjects
}
