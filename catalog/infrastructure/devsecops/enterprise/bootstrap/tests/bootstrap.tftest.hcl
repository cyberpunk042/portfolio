# terraform test, against mock providers: no AWS or GitHub credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/org-config-recorder" }
  }
}

mock_provider "aws" {
  alias = "security"

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::222222222222:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::222222222222:role/terraform/mock" }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:ca-central-1:222222222222:key/00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "aws" {
  alias = "log_archive"

  mock_data "aws_kms_alias" {
    defaults = { target_key_arn = "arn:aws:kms:ca-central-1:333333333333:key/11111111-1111-1111-1111-111111111111" }
  }
}

# Both are adopted with import blocks; mock providers cannot import, so
# their values are given here.
override_resource {
  target = aws_s3_bucket.state
  values = {
    id     = "tfstate-security-222222222222"
    bucket = "tfstate-security-222222222222"
    arn    = "arn:aws:s3:::tfstate-security-222222222222"
  }
}

override_resource {
  target = aws_organizations_organization.this
  values = { id = "o-exampleorg1" }
}

mock_provider "github" {}

variables {
  accounts = {
    management  = "111111111111"
    security    = "222222222222"
    log_archive = "333333333333"
  }
  organization_id = "o-exampleorg1"
  region          = "ca-central-1"
  state_bucket    = "tfstate-security-222222222222"
  security_repository = {
    owner    = "example-org"
    name     = "security-baseline"
    owner_id = 1000001
    id       = 3000003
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
    condition = jsondecode(local.security_trust_policies.plan).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:example-org@1000001/security-baseline@3000003:pull_request",
      "repo:example-org@1000001/security-baseline@3000003:ref:refs/heads/main",
    ]
    error_message = "terraform-plan trusts pull requests and main of the security repository, in the immutable format, nothing else."
  }
  assert {
    condition = alltrue([
      for scope in ["log-archive", "security", "organization", "github"] :
      jsondecode(local.security_trust_policies["apply-${scope}"]).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org@1000001/security-baseline@3000003:environment:infra-${scope}"]
    ])
    error_message = "Each apply role trusts jobs of its own infra-<scope> environment only."
  }
  assert {
    condition     = alltrue([for p in values(local.security_trust_policies) : jsondecode(p).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"])
    error_message = "Every role must require the STS audience."
  }
  assert {
    condition     = toset([for r in aws_iam_role.security : r.path]) == toset(["/terraform/"])
    error_message = "Every Terraform role lives under /terraform/, the path the SCP protects."
  }
}

run "legacy_subjects" {
  command = apply

  variables {
    subject_format = "legacy"
  }

  assert {
    condition     = jsondecode(local.security_trust_policies["apply-security"]).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == ["repo:example-org/security-baseline:environment:infra-security"]
    error_message = "The legacy format must drop the numeric IDs."
  }
}

run "log_archive_roles_trust_one_security_role_each" {
  command = apply

  assert {
    condition = {
      for key, policy in local.log_archive_trust_policies : key => jsondecode(policy).Statement[0].Principal.AWS
      } == {
      plan  = "arn:aws:iam::222222222222:role/terraform/terraform-plan"
      apply = "arn:aws:iam::222222222222:role/terraform/terraform-apply-log-archive"
    }
    error_message = "log-archive's terraform-plan and terraform-apply trust exactly one role of the security account each; no OIDC there."
  }
  assert {
    condition = (
      [for s in jsondecode(local.security_role_policies.plan).Statement : s.Resource if s.Sid == "ChainToLogArchivePlan"] == ["arn:aws:iam::333333333333:role/terraform/terraform-plan"] &&
      [for s in jsondecode(local.security_role_policies["apply-log-archive"]).Statement : s.Resource if s.Sid == "ChainToLogArchiveApply"] == ["arn:aws:iam::333333333333:role/terraform/terraform-apply"]
    )
    error_message = "The plan role chains to log-archive's plan role, the log-archive apply role to its apply role, nothing else."
  }
  assert {
    condition = !anytrue(flatten([
      for key, policy in local.security_role_policies : [
        for s in jsondecode(policy).Statement : contains(flatten([lookup(s, "Action", [])]), "sts:AssumeRole") if key != "plan" && key != "apply-log-archive"
      ]
    ]))
    error_message = "No other role may assume a role."
  }
}

run "no_role_can_create_principals" {
  command = apply

  # Every IAM action any CI role is allowed, across all its statements.
  assert {
    condition = toset(flatten([
      for policy in concat(values(local.security_role_policies), [local.log_archive_apply_policy]) : [
        for s in jsondecode(policy).Statement :
        [for a in flatten([lookup(s, "Action", [])]) : a if startswith(a, "iam:")] if s.Effect == "Allow"
      ]
    ])) == toset(["iam:CreateServiceLinkedRole", "iam:PassRole"])
    error_message = "IAM writes are limited to service-linked roles and passing the aggregator's role."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.security_role_policies["apply-security"]).Statement :
      s.Resource == aws_iam_role.config_aggregator.arn && s.Condition.StringEquals["iam:PassedToService"] == "config.amazonaws.com"
      if contains(flatten([lookup(s, "Action", [])]), "iam:PassRole")
    ])
    error_message = "PassRole is limited to the aggregator role, to AWS Config."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.security_role_policies["apply-security"]).Statement :
      try(length(s.Condition.StringEquals["iam:AWSServiceName"]) > 0, false)
      if contains(flatten([lookup(s, "Action", [])]), "iam:CreateServiceLinkedRole")
    ])
    error_message = "Service-linked roles must be limited to named services."
  }
  assert {
    condition = !anytrue(flatten([
      for policy in concat(values(local.security_role_policies), [local.log_archive_apply_policy]) : [
        for s in jsondecode(policy).Statement :
        contains(flatten([lookup(s, "Action", [])]), "*") || contains(flatten([lookup(s, "Action", [])]), "iam:*") || contains(flatten([lookup(s, "Action", [])]), "organizations:*")
      ]
    ]))
    error_message = "No role may hold a wildcard over all actions, all of IAM or all of Organizations."
  }
}

run "organization_role_manages_policies_only" {
  command = apply

  assert {
    condition = toset(flatten([
      for s in jsondecode(local.security_role_policies["apply-organization"]).Statement : flatten([s.Action]) if s.Effect == "Allow" && s.Sid == "GuardrailPolicies"
      ])) == toset([
      "organizations:CreatePolicy", "organizations:UpdatePolicy", "organizations:DeletePolicy",
      "organizations:AttachPolicy", "organizations:DetachPolicy",
      "organizations:TagResource", "organizations:UntagResource",
    ])
    error_message = "terraform-apply-organization writes policies and their attachments, nothing else of the organisation."
  }
  assert {
    condition = toset([
      for s in jsondecode(local.delegation_policy).Statement : s.Condition.StringLikeIfExists["organizations:PolicyType"] if can(s.Condition)
      ]) == toset([
      ["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY", "DECLARATIVE_POLICY_EC2"],
    ])
    error_message = "The delegation policy lets the security account manage SCPs, RCPs and EC2 declarative policies only."
  }
  assert {
    condition     = alltrue([for s in jsondecode(local.delegation_policy).Statement : s.Principal.AWS == "arn:aws:iam::222222222222:root"])
    error_message = "Only the security account is delegated."
  }
}

run "audit_logs_are_out_of_reach" {
  command = apply

  assert {
    condition = anytrue([
      for s in jsondecode(local.log_archive_apply_policy).Statement :
      s.Effect == "Deny" &&
      length(setsubtract(["s3:BypassGovernanceRetention", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:DeleteBucket"], s.Action)) == 0 &&
      length(setsubtract([
        "arn:aws:s3:::org-audit-archive-333333333333", "arn:aws:s3:::org-audit-archive-333333333333/*",
        "arn:aws:s3:::org-config-history-333333333333", "arn:aws:s3:::org-config-history-333333333333/*",
      ], s.Resource)) == 0
      if s.Sid == "ProtectAuditLogs"
    ])
    error_message = "log-archive's terraform-apply must be denied bypassing the lock and deleting logs or log buckets."
  }
  assert {
    condition = anytrue([
      for s in jsondecode(local.security_role_policies["apply-security"]).Statement :
      s.Effect == "Deny" && s.Resource == aws_kms_key.state.arn &&
      toset(s.NotAction) == toset(["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:DescribeKey"])
    ])
    error_message = "terraform-apply-security manages keys and must be denied everything but usage of the state key."
  }
  assert {
    condition = !anytrue(flatten([
      for policy in values(local.security_role_policies) : [
        for s in jsondecode(policy).Statement : anytrue([for a in flatten([lookup(s, "Action", [])]) : startswith(a, "cloudtrail:")]) if s.Effect == "Allow"
      ]
    ]))
    error_message = "No CI role writes CloudTrail: the organisation trail is the management account's, applied by an administrator."
  }
}

run "state_only_roles" {
  command = apply

  assert {
    condition = toset(flatten([
      for s in jsondecode(local.security_role_policies["apply-github"]).Statement : flatten([s.Resource])
      ])) == toset([
      "arn:aws:s3:::tfstate-security-222222222222",
      "arn:aws:s3:::tfstate-security-222222222222/github/*",
      "arn:aws:s3:::tfstate-security-222222222222/github/*.tflock",
      aws_kms_key.state.arn,
    ])
    error_message = "terraform-apply-github touches its own state in AWS, nothing else."
  }
  assert {
    condition     = toset(keys(aws_iam_role_policy_attachment.security_read_only)) == toset(["plan", "apply-security", "apply-organization"])
    error_message = "ReadOnlyAccess in the security account for the plan, security and organization roles only."
  }
}

run "each_apply_role_is_confined_to_its_state_prefix" {
  command = apply

  assert {
    condition = toset([
      for s in jsondecode(aws_s3_bucket_policy.state.policy).Statement : s.NotResource if can(s.NotResource)
      ]) == toset([
      for scope in ["log-archive", "security", "organization", "github"] : "arn:aws:s3:::tfstate-security-222222222222/${scope}/*"
    ])
    error_message = "The bucket policy must deny each apply role every prefix but its own (ReadOnlyAccess reads all objects)."
  }
  assert {
    condition     = alltrue([for s in jsondecode(aws_s3_bucket_policy.state.policy).Statement : can(regex("^[A-Za-z0-9]+$", s.Sid))])
    error_message = "IAM statement IDs are alphanumeric."
  }
}

run "plan_role_writes_only_lock_files" {
  command = apply

  assert {
    condition = alltrue([
      for s in jsondecode(local.security_role_policies.plan).Statement :
      endswith(s.Resource, ".tflock") if anytrue([for a in flatten([s.Action]) : contains(["s3:PutObject", "s3:DeleteObject"], a)])
    ])
    error_message = "terraform-plan may write lock files only."
  }
}

run "organisation_is_adopted_with_its_guardrails" {
  command = apply

  assert {
    condition     = toset(aws_organizations_organization.this.enabled_policy_types) == toset(["DECLARATIVE_POLICY_EC2", "RESOURCE_CONTROL_POLICY", "SERVICE_CONTROL_POLICY"])
    error_message = "SCPs, RCPs and EC2 declarative policies must be enabled."
  }
  assert {
    condition     = toset(aws_iam_organizations_features.this.enabled_features) == toset(["RootCredentialsManagement", "RootSessions"])
    error_message = "Member accounts' root credentials are managed centrally."
  }
  assert {
    condition = (
      aws_guardduty_organization_admin_account.security.admin_account_id == "222222222222" &&
      aws_securityhub_organization_admin_account.security.admin_account_id == "222222222222" &&
      aws_inspector2_delegated_admin_account.security.account_id == "222222222222" &&
      alltrue([for d in aws_organizations_delegated_administrator.security : d.account_id == "222222222222"])
    )
    error_message = "Every security service is delegated to the security account."
  }
}

run "keeps_trusted_services" {
  command = apply

  variables {
    extra_service_access_principals = ["sso.amazonaws.com"]
  }

  assert {
    condition     = contains(aws_organizations_organization.this.aws_service_access_principals, "sso.amazonaws.com") && contains(aws_organizations_organization.this.aws_service_access_principals, "guardduty.amazonaws.com")
    error_message = "Services the organisation already trusts are kept beside the security services."
  }
}

run "nothing_delivers_before_the_log_archive_exists" {
  command = apply

  assert {
    condition     = length(aws_config_configuration_recorder.management) == 0 && length(aws_cloudtrail.organization) == 0
    error_message = "The trail and the management recorder wait for the second apply (the log archive must exist)."
  }
}

run "organisation_trail_once_the_archive_exists" {
  command = apply

  variables {
    log_archive_ready = true
  }

  assert {
    condition = (
      aws_cloudtrail.organization[0].is_organization_trail &&
      aws_cloudtrail.organization[0].is_multi_region_trail &&
      aws_cloudtrail.organization[0].enable_log_file_validation &&
      aws_cloudtrail.organization[0].s3_bucket_name == "org-audit-archive-333333333333" &&
      aws_cloudtrail.organization[0].kms_key_id == "arn:aws:kms:ca-central-1:333333333333:key/11111111-1111-1111-1111-111111111111"
    )
    error_message = "One validated, multi-region organisation trail into the log-archive account's archive and key."
  }
  assert {
    condition     = aws_cloudtrail.organization[0].name == "organization-trail"
    error_message = "../log-archive's policies admit this trail name, in the management account, only."
  }
}

run "management_account_recorded_into_its_own_prefix" {
  command = apply

  variables {
    log_archive_ready = true
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.management_config_delivery[0].policy).Statement : s.Resource if s.Sid == "OwnPrefix"
    ] == ["arn:aws:s3:::org-config-history-333333333333/AWSLogs/111111111111/Config/*"]
    error_message = "The management recorder writes its own account's prefix of the history bucket only."
  }
  assert {
    condition     = aws_iam_role.management_config[0].name == "org-config-recorder" && aws_config_configuration_recorder_status.management[0].is_enabled
    error_message = "The recorder role carries the organisation-wide name the bucket policy trusts, and the recorder runs."
  }
}

run "every_apply_waits_for_a_security_reviewer" {
  command = apply

  assert {
    condition = alltrue([
      for e in github_repository_environment.infra :
      !e.can_admins_bypass && e.prevent_self_review && toset(e.reviewers[0].teams) == toset([4000004])
    ])
    error_message = "Every infra-* environment needs a security reviewer, who cannot approve their own run, and admins cannot bypass them."
  }
  assert {
    condition     = toset([for v in github_actions_environment_variable.apply_role : v.environment]) == toset(["infra-log-archive", "infra-security", "infra-organization", "infra-github"])
    error_message = "Each apply role ARN is visible to its own environment only."
  }
  assert {
    condition     = toset([for p in github_repository_environment_deployment_policy.infra_main : p.branch_pattern]) == toset(["main"])
    error_message = "Only main may deploy to the infra-* environments."
  }
}

run "variables_hold_no_secret" {
  command = apply

  assert {
    condition = toset(keys(github_actions_variable.security)) == toset([
      "AWS_REGION", "ACCOUNTS", "ORGANIZATION_ID", "TF_STATE_BUCKET", "TF_PLAN_ROLE_ARN",
      "GH_PLAN_APP_CLIENT_ID", "GH_APPLY_APP_CLIENT_ID",
    ])
    error_message = "Exactly the identifiers the workflows read; the App keys are secrets set by hand."
  }
}

run "security_repository_main_needs_two_reviews" {
  command = apply

  assert {
    condition = (
      length(github_repository_ruleset.security_main.bypass_actors) == 0 &&
      github_repository_ruleset.security_main.rules[0].pull_request[0].required_approving_review_count >= 2 &&
      github_repository_ruleset.security_main.rules[0].pull_request[0].require_code_owner_review &&
      [for c in github_repository_ruleset.security_main.rules[0].required_status_checks[0].required_check : c if c.context == "terraform-ok"][0].integration_id == 15368
    )
    error_message = "main needs two reviews, one by a code owner, and terraform-ok from GitHub Actions, with no bypass."
  }
}

run "names_contract" {
  command = plan

  # Each root asserts the part of this map it uses.
  assert {
    condition = local.names == {
      trail                  = "organization-trail"
      archive_bucket         = "org-audit-archive-333333333333"
      config_bucket          = "org-config-history-333333333333"
      log_key_alias          = "alias/org-audit-logs"
      alerts_key_alias       = "alias/security-alerts"
      alerts_topic           = "security-alerts"
      findings_rule          = "securityhub-findings"
      root_rule              = "root-credential-use"
      analyzer               = "organization-analyzer"
      unused_analyzer        = "organization-unused-access"
      config_aggregator      = "organization"
      config_aggregator_role = "config-aggregator"
      config_stack_set       = "config-recorder"
      config_recorder_role   = "org-config-recorder"
    }
    error_message = "The apply roles are scoped to these names; change the roots' locals.tf too."
  }
}

run "rejects_shared_accounts" {
  command = plan

  variables {
    accounts = { management = "111111111111", security = "111111111111", log_archive = "333333333333" }
  }

  expect_failures = [var.accounts]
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
