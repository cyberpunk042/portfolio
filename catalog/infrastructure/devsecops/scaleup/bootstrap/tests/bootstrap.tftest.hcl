# terraform test, against mock providers: no AWS or GitHub credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/terraform/mock" }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:ca-central-1:111122223333:key/00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

# The state bucket is adopted with an import block (state.tf); mock
# providers cannot import, so its values are given here.
override_resource {
  target = aws_s3_bucket.state
  values = {
    id     = "tfstate-security-111122223333"
    bucket = "tfstate-security-111122223333"
    arn    = "arn:aws:s3:::tfstate-security-111122223333"
  }
}

mock_provider "github" {}

variables {
  account_id   = "111122223333"
  region       = "ca-central-1"
  state_bucket = "tfstate-security-111122223333"
  security_repository = {
    owner    = "example-org"
    name     = "security-infra"
    owner_id = 1000001
    id       = 3000003
  }
  app_repository = {
    owner    = "example-org"
    name     = "example-app"
    owner_id = 1000001
    id       = 2000002
  }
  security_reviewers = { teams = [4000004] }
  github_apps = {
    plan_client_id  = "Iv23liPLAN"
    apply_client_id = "Iv23liAPPLY"
  }
}

run "trust_is_exact_per_role" {
  command = apply

  assert {
    condition = jsondecode(local.trust_policies.plan).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@1000001/security-infra@3000003:pull_request",
      "repo:example-org@1000001/security-infra@3000003:ref:refs/heads/main",
    ]
    error_message = "terraform-plan trusts pull requests and main of the security repository, in the immutable format, nothing else."
  }
  assert {
    condition = alltrue([
      for scope in ["account", "github"] :
      jsondecode(local.trust_policies[scope]).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org@1000001/security-infra@3000003:environment:infra-${scope}"]
    ])
    error_message = "Each apply role trusts jobs of its own infra-<scope> environment only."
  }
  assert {
    condition     = alltrue([for p in values(local.trust_policies) : jsondecode(p).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"])
    error_message = "Every role must require the STS audience."
  }
  assert {
    condition     = !strcontains(join(" ", values(local.trust_policies)), "example-app")
    error_message = "The application repository must not be able to assume any Terraform role."
  }
}

run "legacy_subjects" {
  command = apply

  variables {
    subject_format = "legacy"
  }

  assert {
    condition     = jsondecode(local.trust_policies.account).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org/security-infra:environment:infra-account"]
    error_message = "The legacy format must drop the numeric IDs."
  }
}

run "account_role_cannot_create_principals" {
  command = apply

  # Every IAM action terraform-apply-account is allowed, across its statements.
  assert {
    condition = toset(flatten([
      for s in jsondecode(local.role_policies.account).Statement :
      [for a in flatten([lookup(s, "Action", [])]) : a if startswith(a, "iam:")] if s.Effect == "Allow"
    ])) == toset(["iam:CreateServiceLinkedRole", "iam:TagRole", "iam:UntagRole", "iam:PassRole"])
    error_message = "terraform-apply-account's IAM writes: service-linked roles, and tagging and passing Config's."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.role_policies.account).Statement :
      s.Resource == "arn:aws:iam::111122223333:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig"
      if anytrue([for a in flatten([lookup(s, "Action", [])]) : contains(["iam:TagRole", "iam:UntagRole", "iam:PassRole"], a)])
    ])
    error_message = "Tagging and passing a role is limited to AWS Config's service-linked role."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.role_policies.account).Statement :
      try(length(s.Condition.StringEquals["iam:AWSServiceName"]) > 0, false)
      if contains(flatten([lookup(s, "Action", [])]), "iam:CreateServiceLinkedRole")
    ])
    error_message = "Service-linked roles must be limited to named services."
  }
  assert {
    condition = !anytrue([
      for s in jsondecode(local.role_policies.account).Statement :
      contains(flatten([lookup(s, "Action", [])]), "*") || contains(flatten([lookup(s, "Action", [])]), "iam:*")
    ])
    error_message = "terraform-apply-account must not hold a wildcard over all actions or all of IAM."
  }
}

run "audit_logs_are_out_of_reach" {
  command = apply

  assert {
    condition = anytrue([
      for s in jsondecode(local.role_policies.account).Statement :
      s.Effect == "Deny" &&
      length(setsubtract(["s3:BypassGovernanceRetention", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:DeleteBucket"], s.Action)) == 0 &&
      length(setsubtract([
        "arn:aws:s3:::audit-archive-111122223333", "arn:aws:s3:::audit-archive-111122223333/*",
        "arn:aws:s3:::config-history-111122223333", "arn:aws:s3:::config-history-111122223333/*",
      ], s.Resource)) == 0
      if s.Sid == "ProtectAuditLogs"
    ])
    error_message = "terraform-apply-account must be denied bypassing the lock and deleting logs or log buckets."
  }
  assert {
    condition = anytrue([
      for s in jsondecode(local.role_policies.account).Statement :
      s.Effect == "Deny" && s.Resource == aws_kms_key.state.arn &&
      toset(s.NotAction) == toset(["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:DescribeKey"])
    ])
    error_message = "terraform-apply-account must be denied everything but usage of the state key."
  }
}

run "github_role_has_its_state_only" {
  command = apply

  assert {
    condition = toset(flatten([
      for s in jsondecode(local.role_policies.github).Statement : flatten([s.Resource])
      ])) == toset([
      "arn:aws:s3:::tfstate-security-111122223333",
      "arn:aws:s3:::tfstate-security-111122223333/github/*",
      "arn:aws:s3:::tfstate-security-111122223333/github/*.tflock",
      aws_kms_key.state.arn,
    ])
    error_message = "terraform-apply-github touches its own state in AWS, nothing else."
  }
  assert {
    condition     = toset(keys(aws_iam_role_policy_attachment.read_only)) == toset(["plan", "account"])
    error_message = "ReadOnlyAccess for the plan and account roles only."
  }
}

run "each_apply_role_is_confined_to_its_state_prefix" {
  command = apply

  assert {
    condition = toset([
      for s in jsondecode(aws_s3_bucket_policy.state.policy).Statement : s.NotResource if can(s.NotResource)
      ]) == toset([
      "arn:aws:s3:::tfstate-security-111122223333/account/*",
      "arn:aws:s3:::tfstate-security-111122223333/github/*",
    ])
    error_message = "The bucket policy must deny each apply role every prefix but its own (ReadOnlyAccess reads all objects)."
  }
}

run "plan_role_writes_only_lock_files" {
  command = apply

  assert {
    condition = alltrue([
      for s in jsondecode(local.role_policies.plan).Statement :
      endswith(s.Resource, ".tflock") if anytrue([for a in flatten([s.Action]) : contains(["s3:PutObject", "s3:DeleteObject"], a)])
    ])
    error_message = "terraform-plan may write lock files only."
  }
}

run "every_apply_waits_for_a_security_reviewer" {
  command = apply

  assert {
    condition = alltrue([
      for e in github_repository_environment.infra :
      !e.can_admins_bypass && e.prevent_self_review && toset(e.reviewers[0].teams) == toset([4000004])
    ])
    error_message = "Both infra-* environments need a security reviewer, who cannot approve their own run, and admins cannot bypass them."
  }
  assert {
    condition     = toset([for p in github_repository_environment_deployment_policy.infra_main : p.branch_pattern]) == toset(["main"])
    error_message = "Only main may deploy to the infra-* environments."
  }
  assert {
    condition     = toset([for v in github_actions_environment_variable.apply_role : v.environment]) == toset(["infra-account", "infra-github"])
    error_message = "Each apply role ARN is visible to its own environment only."
  }
}

run "variables_hold_no_secret" {
  command = apply

  assert {
    condition = toset(keys(github_actions_variable.security)) == toset([
      "AWS_REGION", "AWS_ACCOUNT_ID", "TF_STATE_BUCKET", "TF_PLAN_ROLE_ARN", "APP_REPOSITORY",
      "GH_PLAN_APP_CLIENT_ID", "GH_APPLY_APP_CLIENT_ID",
    ])
    error_message = "Exactly the identifiers the workflows read; the App keys are secrets set by hand."
  }
  assert {
    condition     = jsondecode(github_actions_variable.security["APP_REPOSITORY"].value).name == "example-app"
    error_message = "APP_REPOSITORY must carry the application repository."
  }
}

run "security_repository_main_requires_terraform_ok" {
  command = apply

  assert {
    condition = (
      length(github_repository_ruleset.security_main.bypass_actors) == 0 &&
      github_repository_ruleset.security_main.rules[0].pull_request[0].required_approving_review_count >= 1 &&
      [for c in github_repository_ruleset.security_main.rules[0].required_status_checks[0].required_check : c if c.context == "terraform-ok"][0].integration_id == 15368
    )
    error_message = "main of the security repository needs a reviewed pull request and terraform-ok from GitHub Actions, with no bypass."
  }
}

run "account_names_contract" {
  command = plan

  # Same map as account/tests/account.tftest.hcl asserts.
  assert {
    condition = local.account == {
      trail           = "account-trail"
      archive_bucket  = "audit-archive-111122223333"
      config_bucket   = "config-history-111122223333"
      access_logs     = "s3-access-logs-111122223333"
      key_alias       = "alias/security-baseline"
      alerts_topic    = "security-alerts"
      findings_rule   = "securityhub-findings"
      root_rule       = "root-credential-use"
      analyzer        = "account-analyzer"
      unused_analyzer = "unused-access-analyzer"
      budget          = "monthly-cost"
    }
    error_message = "terraform-apply-account is scoped to these names; change account/locals.tf too."
  }
}

run "rejects_no_reviewer" {
  command = plan

  variables {
    security_reviewers = {}
  }

  expect_failures = [var.security_reviewers]
}

run "rejects_one_app_for_both" {
  command = plan

  variables {
    github_apps = { plan_client_id = "Iv23liSAME", apply_client_id = "Iv23liSAME" }
  }

  expect_failures = [var.github_apps]
}
