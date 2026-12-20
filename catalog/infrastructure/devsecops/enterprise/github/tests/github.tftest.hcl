# terraform test, against a mock provider: no GitHub credentials.
mock_provider "github" {}

variables {
  github_organization = "example-org"
  required_workflow = {
    repository_id = 5000005
    path          = ".github/workflows/security.yml"
  }
  excluded_repositories = ["security-baseline"]
}

run "actions_are_pinned_and_allow_listed" {
  command = apply

  assert {
    condition = (
      github_actions_organization_permissions.this.sha_pinning_required &&
      github_actions_organization_permissions.this.allowed_actions == "selected" &&
      !github_actions_organization_permissions.this.allowed_actions_config[0].verified_allowed
    )
    error_message = "Only allow-listed actions, pinned to a commit SHA; 'verified creator' is not an allow list."
  }
}

run "workflow_token_is_read_only" {
  command = apply

  assert {
    condition = (
      github_actions_organization_workflow_permissions.this.default_workflow_permissions == "read" &&
      !github_actions_organization_workflow_permissions.this.can_approve_pull_request_reviews
    )
    error_message = "GITHUB_TOKEN is read-only by default and can never approve a pull request."
  }
}

run "every_default_branch_has_the_floor" {
  command = apply

  assert {
    condition = (
      length(github_organization_ruleset.security_baseline.bypass_actors) == 0 &&
      github_organization_ruleset.security_baseline.enforcement == "active" &&
      tolist(github_organization_ruleset.security_baseline.conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH"]) &&
      tolist(github_organization_ruleset.security_baseline.conditions[0].repository_name[0].include) == tolist(["~ALL"])
    )
    error_message = "Every repository's default branch, active, no bypass."
  }
  assert {
    condition = (
      github_organization_ruleset.security_baseline.rules[0].deletion &&
      github_organization_ruleset.security_baseline.rules[0].non_fast_forward &&
      github_organization_ruleset.security_baseline.rules[0].pull_request[0].required_approving_review_count >= 1 &&
      github_organization_ruleset.security_baseline.rules[0].pull_request[0].require_last_push_approval
    )
    error_message = "No deletion or force push; a reviewed pull request whose last push someone else approved."
  }
  assert {
    condition = [
      for w in github_organization_ruleset.security_baseline.rules[0].required_workflows[0].required_workflow : [w.repository_id, w.path, w.ref]
    ] == [[5000005, ".github/workflows/security.yml", "refs/heads/main"]]
    error_message = "The central security workflow runs on every pull request, from main of its repository."
  }
  assert {
    condition     = github_organization_ruleset.security_baseline.rules[0].required_workflows[0].do_not_enforce_on_create
    error_message = "Creating a repository or a branch must not be blocked by a workflow that has no pull request to run on."
  }
  assert {
    condition = [
      for t in github_organization_ruleset.security_baseline.rules[0].required_code_scanning[0].required_code_scanning_tool : [t.tool, t.security_alerts_threshold, t.alerts_threshold]
    ] == [["CodeQL", "high_or_higher", "errors"]]
    error_message = "CodeQL results are required and high or critical alerts block the merge."
  }
}

run "rejects_workflow_outside_workflows_dir" {
  command = plan

  variables {
    required_workflow = { repository_id = 5000005, path = "security.yml" }
  }

  expect_failures = [var.required_workflow]
}

run "rejects_unblocking_threshold" {
  command = plan

  variables {
    code_scanning = { security_alerts_threshold = "none" }
  }

  expect_failures = [var.code_scanning]
}

run "rejects_bad_action_pattern" {
  command = plan

  variables {
    allowed_action_patterns = ["*"]
  }

  expect_failures = [var.allowed_action_patterns]
}
