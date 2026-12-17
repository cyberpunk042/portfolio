mock_provider "aws" {
  source = "../../tests/mocks"
}

mock_provider "github" {}

variables {
  name                = "production"
  kubernetes_version  = "1.36"
  vpc_cidr            = "10.20.0.0/16"
  single_nat_gateway  = false
  deletion_protection = true
  app_url             = "https://app.example.com"
  subject_format      = "immutable"
  app_repository = {
    owner    = "acme"
    name     = "web"
    owner_id = 1111
    id       = 2222
  }
  reviewers = {
    teams = [42]
  }
}

run "deploy_job_contract_is_complete" {
  assert {
    condition     = toset(keys(output.github_variables)) == toset(["AWS_DEPLOY_ROLE_ARN", "EKS_CLUSTER", "APP_URL"])
    error_message = "The environment variables are exactly those the deploy job reads."
  }

  assert {
    condition     = output.github_variables["EKS_CLUSTER"] == "production"
    error_message = "EKS_CLUSTER names this environment's cluster."
  }
}

run "deploy_role_trusts_its_environment_only" {
  assert {
    condition     = module.deploy_role.subjects == ["repo:acme@1111/web@2222:environment:production"]
    error_message = "Only jobs in the production environment may deploy to production."
  }
}

run "only_the_apply_role_is_cluster_admin" {
  assert {
    condition     = keys(module.eks.admin_access) == ["arn:aws:iam::111122223333:role/terraform/terraform-apply-production"]
    error_message = "Only this environment's apply role is cluster admin."
  }
}

run "reviewers_refuse_self_review" {
  assert {
    condition     = github_repository_environment.this.prevent_self_review && length(github_repository_environment.this.reviewers) == 1
    error_message = "With reviewers, the author of a change cannot approve its deployment."
  }

  assert {
    condition     = github_repository_environment_deployment_policy.main.branch_pattern == "main"
    error_message = "Deployments come from main only."
  }
}

run "no_reviewers_in_staging" {
  variables {
    name      = "staging"
    reviewers = null
  }

  assert {
    condition     = length(github_repository_environment.this.reviewers) == 0 && !github_repository_environment.this.prevent_self_review
    error_message = "Staging deploys without a human gate."
  }
}

run "plain_http_url_is_refused" {
  command = plan

  variables {
    app_url = "http://app.example.com"
  }

  expect_failures = [var.app_url]
}
