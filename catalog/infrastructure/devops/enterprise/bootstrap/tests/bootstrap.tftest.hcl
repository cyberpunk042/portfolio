mock_provider "aws" {
  alias  = "shared"
  source = "../tests/mocks"
}

mock_provider "aws" {
  alias  = "staging"
  source = "../tests/mocks"
}

mock_provider "aws" {
  alias  = "production"
  source = "../tests/mocks"
}

mock_provider "github" {}

# Mock providers invent ARNs; the baselines validate the shape of the hub
# role ARNs they trust, so the hub roles get their real ones.
override_resource {
  target = module.hub_plan.aws_iam_role.this
  values = { arn = "arn:aws:iam::999988887777:role/terraform/hub-plan" }
}

override_resource {
  target = module.hub_apply["shared"].aws_iam_role.this
  values = { arn = "arn:aws:iam::999988887777:role/terraform/hub-apply-shared" }
}

override_resource {
  target = module.hub_apply["staging"].aws_iam_role.this
  values = { arn = "arn:aws:iam::999988887777:role/terraform/hub-apply-staging" }
}

override_resource {
  target = module.hub_apply["production"].aws_iam_role.this
  values = { arn = "arn:aws:iam::999988887777:role/terraform/hub-apply-production" }
}

# The state buckets are adopted with import blocks; mock providers cannot
# import, so the resources get fixed values instead.
override_resource {
  target = module.shared_account.aws_s3_bucket.state
  values = { id = "acme-tfstate-shared", bucket = "acme-tfstate-shared", arn = "arn:aws:s3:::acme-tfstate-shared" }
}

override_resource {
  target = module.staging_account.aws_s3_bucket.state
  values = { id = "acme-tfstate-staging", bucket = "acme-tfstate-staging", arn = "arn:aws:s3:::acme-tfstate-staging" }
}

override_resource {
  target = module.production_account.aws_s3_bucket.state
  values = { id = "acme-tfstate-production", bucket = "acme-tfstate-production", arn = "arn:aws:s3:::acme-tfstate-production" }
}

variables {
  accounts = {
    shared     = "999988887777"
    staging    = "222233334444"
    production = "555566667777"
  }
  state_buckets = {
    shared     = "acme-tfstate-shared"
    staging    = "acme-tfstate-staging"
    production = "acme-tfstate-production"
  }
  app_repository    = { owner = "acme", name = "monorepo", owner_id = 1111, id = 2222 }
  gitops_repository = { owner = "acme", name = "platform-deployments", owner_id = 1111, id = 4444 }
  infra_repository  = { owner = "acme", name = "infra", owner_id = 1111, id = 3333 }
  change_approvers  = { teams = [42] }
}

run "only_the_hub_trusts_github" {
  assert {
    condition     = module.hub_plan.subjects == ["repo:acme@1111/infra@3333:pull_request", "repo:acme@1111/infra@3333:ref:refs/heads/main"]
    error_message = "hub-plan trusts pull requests and main of the infra repository, nothing else."
  }

  assert {
    condition = alltrue([
      for scope in ["shared", "staging", "production"] :
      module.hub_apply[scope].subjects == ["repo:acme@1111/infra@3333:environment:infra-${scope}"]
    ])
    error_message = "Each hub apply role must trust exactly its infra-<scope> environment."
  }
}

run "hub_apply_reaches_its_own_account_only" {
  assert {
    condition     = jsondecode(local.hub_policies["apply-staging"]).Statement[0].Resource == "arn:aws:iam::222233334444:role/terraform/terraform-apply"
    error_message = "hub-apply-staging may assume the staging account's apply role and nothing else."
  }

  assert {
    condition     = jsondecode(local.hub_policies["apply-production"]).Statement[0].Resource == "arn:aws:iam::555566667777:role/terraform/terraform-apply"
    error_message = "hub-apply-production may assume the production account's apply role and nothing else."
  }

  assert {
    condition = alltrue([
      for p in values(local.hub_policies) : length(jsondecode(p).Statement) == 1 && jsondecode(p).Statement[0].Effect == "Allow"
    ])
    error_message = "Hub roles hold a single chaining statement each: no permissions of their own."
  }
}

run "hub_plan_reaches_plan_roles_only" {
  assert {
    condition = jsondecode(local.hub_policies.plan).Statement[0].Resource == [
      "arn:aws:iam::999988887777:role/terraform/terraform-plan",
      "arn:aws:iam::222233334444:role/terraform/terraform-plan",
      "arn:aws:iam::555566667777:role/terraform/terraform-plan",
    ]
    error_message = "hub-plan may assume the three plan roles and no apply role."
  }
}

run "workload_accounts_trust_the_hub" {
  assert {
    condition     = jsondecode(module.production_account.trust_policy_apply).Statement[0].Principal.AWS == "arn:aws:iam::999988887777:role/terraform/hub-apply-production"
    error_message = "The production apply role must trust hub-apply-production alone."
  }

  assert {
    condition     = module.shared_account.github_connection_arn == null && module.staging_account.github_connection_arn != null
    error_message = "Only the workload accounts get a GitHub connection."
  }
}

run "production_needs_an_approver_and_main" {
  assert {
    condition     = length(github_repository_environment.infra["production"].reviewers) == 1 && github_repository_environment.infra["production"].prevent_self_review
    error_message = "infra-production must require an approver other than the author."
  }

  assert {
    condition     = alltrue([for p in github_repository_environment_deployment_policy.infra_main : p.branch_pattern == "main"])
    error_message = "Every infra environment deploys from main only."
  }

  assert {
    condition     = alltrue([for e in github_repository_environment.infra : !e.can_admins_bypass])
    error_message = "Administrators must not bypass the environment gates."
  }

  assert {
    condition     = github_repository_ruleset.infra_main.rules[0].pull_request[0].require_code_owner_review
    error_message = "main needs a code owner's review."
  }
}

run "targets_published_to_the_workflows" {
  assert {
    condition = jsondecode(github_actions_variable.infra["TF_TARGETS"].value).production == {
      account      = "555566667777"
      state_bucket = "acme-tfstate-production"
      plan_role    = "arn:aws:iam::555566667777:role/terraform/terraform-plan"
      apply_role   = "arn:aws:iam::555566667777:role/terraform/terraform-apply"
    }
    error_message = "TF_TARGETS must describe each scope's account, bucket and roles."
  }
}

run "the_same_account_twice_is_refused" {
  command = plan

  variables {
    accounts = {
      shared     = "999988887777"
      staging    = "222233334444"
      production = "222233334444"
    }
  }

  expect_failures = [var.accounts]
}

run "no_approver_is_refused" {
  command = plan

  variables {
    change_approvers = {}
  }

  expect_failures = [var.change_approvers]
}
