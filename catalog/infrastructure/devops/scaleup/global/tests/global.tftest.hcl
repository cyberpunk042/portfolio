mock_provider "aws" {
  source = "../tests/mocks"
}

mock_provider "github" {}

variables {
  app_repository = {
    owner    = "acme"
    name     = "web"
    owner_id = 1111
    id       = 2222
  }
  oidc_provider_arn        = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
}

run "pipeline_contract_is_complete" {
  assert {
    condition     = toset(keys(output.github_variables)) == toset(["AWS_BUILD_ROLE_ARN", "AWS_REGION", "ECR_REGISTRY", "ECR_REPOSITORY"])
    error_message = "The repository-level variables are exactly those the pipeline reads."
  }

  assert {
    condition     = output.github_variables["ECR_REGISTRY"] == "111122223333.dkr.ecr.ca-central-1.amazonaws.com"
    error_message = "ECR_REGISTRY is the registry host, without the repository."
  }
}

run "build_role_pushes_from_main_only" {
  assert {
    condition     = module.build_role.subjects == ["repo:acme@1111/web@2222:ref:refs/heads/main"]
    error_message = "Only main may push images."
  }
}

run "images_are_immutable_and_scanned" {
  assert {
    condition     = aws_ecr_repository.app.image_tag_mutability == "IMMUTABLE" && aws_ecr_repository.app.image_scanning_configuration[0].scan_on_push
    error_message = "Tags never move and every push is scanned."
  }

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.app.policy).rules[0].selection.countType == "imageCountMoreThan"
    error_message = "Images expire by count, never by age."
  }
}

run "main_requires_review_and_ci" {
  assert {
    condition     = github_repository_ruleset.main.rules[0].pull_request[0].required_approving_review_count >= 1
    error_message = "main needs an approving review."
  }

  assert {
    condition     = one(github_repository_ruleset.main.rules[0].required_status_checks[0].required_check).context == "ci-ok"
    error_message = "main needs the pipeline's ci-ok check."
  }
}

run "short_retention_is_refused" {
  command = plan

  variables {
    image_retention_count = 5
  }

  expect_failures = [var.image_retention_count]
}
