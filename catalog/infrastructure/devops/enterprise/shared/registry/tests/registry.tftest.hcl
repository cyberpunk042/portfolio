mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  accounts = {
    shared     = "999988887777"
    staging    = "222233334444"
    production = "555566667777"
  }
  app_repository = { owner = "acme", name = "monorepo", owner_id = 1111, id = 2222 }
}

run "one_repository_per_service" {
  assert {
    condition     = keys(aws_ecr_repository.service) == ["web"]
    error_message = "services.yaml lists web: one repository, named after it."
  }
}

run "images_are_immutable_and_scanned" {
  assert {
    condition = alltrue([
      for r in aws_ecr_repository.service : r.image_tag_mutability == "IMMUTABLE" && r.image_scanning_configuration[0].scan_on_push
    ])
    error_message = "Tags never move and every push is scanned."
  }

  assert {
    condition     = alltrue([for p in aws_ecr_lifecycle_policy.service : jsondecode(p.policy).rules[0].selection.countType == "imageCountMoreThan"])
    error_message = "Images expire by count, never by age."
  }
}

run "workload_accounts_pull_and_nothing_more" {
  assert {
    condition = jsondecode(local.pull_policy).Statement[0].Principal.AWS == [
      "arn:aws:iam::222233334444:root",
      "arn:aws:iam::555566667777:root",
    ]
    error_message = "Staging and production accounts pull; nobody else is granted."
  }

  assert {
    condition = alltrue([
      for a in jsondecode(local.pull_policy).Statement[0].Action : contains(["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], a)
    ])
    error_message = "The repository policy grants read actions only."
  }
}

run "build_role_pushes_from_main_only" {
  assert {
    condition     = module.build_role.subjects == ["repo:acme@1111/monorepo@2222:ref:refs/heads/main"]
    error_message = "Only main may push images."
  }

  assert {
    condition     = module.build_role.name == "build"
    error_message = "shared/github derives AWS_BUILD_ROLE_ARN from the name \"build\"."
  }
}

run "short_retention_is_refused" {
  command = plan

  variables {
    image_retention_count = 7
  }

  expect_failures = [var.image_retention_count]
}
