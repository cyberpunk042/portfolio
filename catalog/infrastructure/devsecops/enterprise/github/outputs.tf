output "ruleset_id" {
  description = "ID of the organisation's security-baseline ruleset."
  value       = github_organization_ruleset.security_baseline.ruleset_id
}
