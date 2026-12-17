mock_provider "github" {}

variables {
  accounts = {
    shared     = "999988887777"
    staging    = "222233334444"
    production = "555566667777"
  }
  app_repository    = { owner = "acme", name = "monorepo", owner_id = 1111, id = 2222 }
  gitops_repository = { owner = "acme", name = "platform-deployments", owner_id = 1111, id = 4444 }
  change_approvers  = { teams = [42] }
}

run "pipeline_contract_is_complete" {
  assert {
    condition     = toset(keys(output.app_variables)) == toset(["AWS_REGION", "AWS_BUILD_ROLE_ARN", "ECR_REGISTRY", "GITOPS_REPOSITORY", "GITOPS_APP_CLIENT_ID"])
    error_message = "The repository variables are exactly those the pipeline reads (its README §6)."
  }

  assert {
    condition     = output.app_variables.ECR_REGISTRY == "999988887777.dkr.ecr.ca-central-1.amazonaws.com" && output.app_variables.AWS_BUILD_ROLE_ARN == "arn:aws:iam::999988887777:role/platform/build"
    error_message = "Registry and build role are in the shared-services account."
  }

  assert {
    condition     = output.app_variables.GITOPS_REPOSITORY == "platform-deployments"
    error_message = "The pipeline wants the GitOps repository's name only."
  }
}

run "changes_land_through_the_merge_queue" {
  assert {
    condition     = length(github_repository_ruleset.app_main.rules[0].merge_queue) == 1
    error_message = "The application's main requires the merge queue."
  }

  assert {
    condition     = one(github_repository_ruleset.app_main.rules[0].required_status_checks[0].required_check).context == "ci-gate"
    error_message = "The queue waits for ci-gate."
  }

  assert {
    condition     = github_repository_ruleset.app_main.rules[0].pull_request[0].require_code_owner_review
    error_message = "A code owner must approve."
  }
}

run "only_the_app_pushes_to_gitops_main" {
  assert {
    condition     = length(github_repository_ruleset.gitops_main.bypass_actors) == 1 && github_repository_ruleset.gitops_main.bypass_actors[0].actor_type == "Integration" && github_repository_ruleset.gitops_main.bypass_actors[0].actor_id == 1234567
    error_message = "The pipeline's App is the one bypass actor of the GitOps repository's main."
  }
}

run "production_needs_an_approver_and_main" {
  assert {
    condition     = length(github_repository_environment.app["production"].reviewers) == 1 && github_repository_environment.app["production"].prevent_self_review
    error_message = "production needs an approver other than the requester."
  }

  assert {
    condition     = alltrue([for p in github_repository_environment_deployment_policy.app_main : p.branch_pattern == "main"])
    error_message = "Both environments deploy from main only."
  }
}

run "gitops_repository_of_another_owner_is_refused" {
  command = plan

  variables {
    gitops_repository = { owner = "someone-else", name = "platform-deployments", owner_id = 9, id = 4444 }
  }

  expect_failures = [var.gitops_repository]
}
