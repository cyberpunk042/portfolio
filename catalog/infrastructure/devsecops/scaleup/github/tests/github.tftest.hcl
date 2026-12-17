# terraform test, against a mock provider: no GitHub credentials.
mock_provider "github" {}

variables {
  app_repository = {
    owner    = "example-org"
    name     = "example-app"
    owner_id = 1000001
    id       = 2000002
  }
}

run "dependabot_alerts_and_updates" {
  command = apply

  assert {
    condition     = github_repository_vulnerability_alerts.app.repository == "example-app" && github_repository_dependabot_security_updates.app.enabled
    error_message = "Dependabot alerts and security updates must be on for the application repository."
  }
}

run "security_gate_is_required_from_actions" {
  command = apply

  assert {
    condition = {
      for c in github_repository_ruleset.security.rules[0].required_status_checks[0].required_check : c.context => c.integration_id
    } == { "security-gate" = 15368 }
    error_message = "security-gate must be required, and only a check reported by GitHub Actions may satisfy it."
  }
  assert {
    condition     = github_repository_ruleset.security.enforcement == "active" && length(github_repository_ruleset.security.bypass_actors) == 0
    error_message = "The ruleset is enforced, with nobody allowed to bypass it."
  }
  assert {
    condition     = github_repository_ruleset.security.conditions[0].ref_name[0].include == tolist(["~DEFAULT_BRANCH"])
    error_message = "The ruleset guards the default branch."
  }
  assert {
    condition     = github_repository_ruleset.security.name != "main"
    error_message = "DevOps · Scale-up owns the ruleset named main; this one layers on top of it."
  }
}

run "codeql_high_alerts_block_the_merge" {
  command = apply

  assert {
    condition = [
      for t in github_repository_ruleset.security.rules[0].required_code_scanning[0].required_code_scanning_tool : t
      ] == [{
        tool                      = "CodeQL"
        security_alerts_threshold = "high_or_higher"
        alerts_threshold          = "errors"
    }]
    error_message = "CodeQL results are required, and High or Critical security alerts block the merge."
  }
}

run "rejects_dropping_the_security_gate" {
  command = plan

  variables {
    required_checks = ["unit-tests"]
  }

  expect_failures = [var.required_checks]
}

run "rejects_a_threshold_that_blocks_nothing" {
  command = plan

  variables {
    code_scanning = { security_alerts_threshold = "none" }
  }

  expect_failures = [var.code_scanning]
}
