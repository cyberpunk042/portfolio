mock_provider "aws" {
  source = "../tests/mocks"
}

mock_provider "github" {}

# The state bucket is adopted with an import block; mock providers cannot
# import, so the resource is given fixed values instead.
override_resource {
  target = aws_s3_bucket.state
  values = {
    id     = "acme-tfstate"
    bucket = "acme-tfstate"
    arn    = "arn:aws:s3:::acme-tfstate"
  }
}

variables {
  state_bucket = "acme-tfstate"
  app_repository = {
    owner    = "acme"
    name     = "web"
    owner_id = 1111
    id       = 2222
  }
  infra_repository = {
    owner    = "acme"
    name     = "infra"
    owner_id = 1111
    id       = 3333
  }
  production_reviewers = {
    teams = [42]
  }
}

run "plan_role_trusts_pull_requests_and_main" {
  assert {
    condition     = module.plan_role.subjects == ["repo:acme@1111/infra@3333:pull_request", "repo:acme@1111/infra@3333:ref:refs/heads/main"]
    error_message = "terraform-plan trusts pull requests and main of the infra repository, nothing else."
  }
}

run "apply_roles_trust_their_environment_only" {
  assert {
    condition = alltrue([
      for scope in ["global", "staging", "production"] :
      module.apply_role[scope].subjects == ["repo:acme@1111/infra@3333:environment:infra-${scope}"]
    ])
    error_message = "Each apply role must trust exactly its infra-<scope> environment."
  }
}

run "staging_cannot_touch_other_scopes" {
  assert {
    condition = contains(
      jsondecode(local.apply_role_policies["staging"]).Statement,
      {
        Sid       = "OtherScopes"
        Effect    = "Deny"
        Action    = "*"
        Resource  = "*"
        Condition = { StringEquals = { "aws:ResourceTag/environment" = ["global", "production"] } }
      }
    )
    error_message = "The staging apply role must deny resources tagged global or production."
  }
}

run "state_prefixes_are_enforced_by_the_bucket" {
  assert {
    condition = contains(
      [for s in jsondecode(aws_s3_bucket_policy.state.policy).Statement : s.NotResource if try(s.Sid, "") == "ApplyRoleStagingOwnPrefixOnly"],
      "arn:aws:s3:::acme-tfstate/staging/*"
    )
    error_message = "The bucket policy must confine the staging apply role to staging/."
  }

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.state.policy).Statement) == 4
    error_message = "One TLS statement and one prefix statement per scope."
  }
}

run "boundary_blocks_iam_outside_platform_path" {
  assert {
    condition = contains(
      [for s in jsondecode(aws_iam_policy.boundary.policy).Statement : s.Sid if s.Effect == "Deny"],
      "NoIamWritesOutsidePlatformPath"
    )
    error_message = "The boundary must deny IAM writes outside /platform/."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_policy.boundary.policy).Statement :
      !contains(try(s.NotResource, []), "arn:aws:iam::111122223333:role/terraform/*") if s.Sid == "NoIamWritesOutsidePlatformPath"
    ])
    error_message = "The Terraform roles must stay out of reach."
  }
}

run "production_needs_a_reviewer_and_main" {
  assert {
    condition     = length(github_repository_environment.infra["production"].reviewers) == 1 && github_repository_environment.infra["production"].prevent_self_review
    error_message = "infra-production must require a reviewer other than the author."
  }

  assert {
    condition     = alltrue([for p in github_repository_environment_deployment_policy.infra_main : p.branch_pattern == "main"])
    error_message = "Every infra environment deploys from main only."
  }

  assert {
    condition     = alltrue([for e in github_repository_environment.infra : !e.can_admins_bypass])
    error_message = "Administrators must not bypass the environment gates."
  }
}

run "no_reviewers_is_refused" {
  command = plan

  variables {
    production_reviewers = {}
  }

  expect_failures = [var.production_reviewers]
}

run "names_match_what_the_other_roots_derive" {
  assert {
    condition     = aws_iam_policy.boundary.name == "platform-boundary" && aws_iam_openid_connect_provider.github.url == "https://token.actions.githubusercontent.com"
    error_message = "global/ and envs/ rebuild the boundary and OIDC provider ARNs from these names."
  }

  assert {
    condition     = alltrue([for scope, role in module.apply_role : role.name == "terraform-apply-${scope}"]) && module.plan_role.name == "terraform-plan"
    error_message = "envs/ rebuild the Terraform role ARNs from these names."
  }
}
