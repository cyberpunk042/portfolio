mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  name        = "deploy-staging"
  description = "test"
  repository = {
    owner    = "acme"
    name     = "web"
    owner_id = 1111
    id       = 2222
  }
  subject_contexts  = ["environment:staging"]
  oidc_provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
}

run "immutable_subjects_by_default" {
  assert {
    condition     = output.subjects == ["repo:acme@1111/web@2222:environment:staging"]
    error_message = "The immutable format is repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>."
  }
}

run "trust_policy_checks_audience_and_exact_subject" {
  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:acme@1111/web@2222:environment:staging"]
    error_message = "The trust policy must require the exact subject."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "The trust policy must require the STS audience."
  }

  assert {
    condition     = !can(jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringLike)
    error_message = "No StringLike (wildcard) condition is allowed."
  }
}

run "legacy_subjects_when_asked" {
  variables {
    subject_format = "legacy"
  }

  assert {
    condition     = output.subjects == ["repo:acme/web:environment:staging"]
    error_message = "The legacy format is repo:OWNER/REPO:<context>."
  }
}

run "roles_live_under_the_platform_path" {
  assert {
    condition     = aws_iam_role.this.path == "/platform/"
    error_message = "Platform roles must use the /platform/ path the apply roles are limited to."
  }
}

run "wildcards_are_refused" {
  command = plan

  variables {
    subject_contexts = ["ref:refs/heads/*"]
  }

  expect_failures = [var.subject_contexts]
}

run "unknown_format_is_refused" {
  command = plan

  variables {
    subject_format = "names"
  }

  expect_failures = [var.subject_format]
}

run "a_malformed_provider_arn_is_refused" {
  command = plan

  variables {
    oidc_provider_arn = "arn:aws:iam::111122223333:oidc-provider/example.com"
  }

  expect_failures = [var.oidc_provider_arn]
}
