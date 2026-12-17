output "ruleset_id" {
  description = "ID of the `security` ruleset on the application repository."
  value       = github_repository_ruleset.security.ruleset_id
}
