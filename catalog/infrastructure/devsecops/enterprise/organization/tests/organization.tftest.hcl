# terraform test, against a mock provider: no AWS credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_organizations_organization" {
    defaults = {
      roots = [{ id = "r-ab12", arn = "arn:aws:organizations::111111111111:root/o-exampleorg1/r-ab12", name = "Root", policy_types = [] }]
    }
  }
}

variables {
  accounts = {
    management  = "111111111111"
    security    = "222222222222"
    log_archive = "333333333333"
  }
  organization_id = "o-exampleorg1"
  region          = "ca-central-1"
}

run "names_contract" {
  command = plan

  # The part of bootstrap's map this root guards (bootstrap/tests).
  assert {
    condition = local.names == {
      archive_bucket         = "org-audit-archive-333333333333"
      config_bucket          = "org-config-history-333333333333"
      log_key_alias          = "alias/org-audit-logs"
      config_aggregator_role = "config-aggregator"
      config_recorder_role   = "org-config-recorder"
    }
    error_message = "The protection policy must name what bootstrap and the other roots create."
  }
}

run "every_policy_fits_and_is_attached_to_the_root" {
  command = apply

  assert {
    condition     = alltrue([for name, p in local.policies : length(p.content) <= 5120 if p.type != "DECLARATIVE_POLICY_EC2"])
    error_message = "An SCP or RCP holds at most 5,120 characters."
  }
  assert {
    condition     = toset([for a in aws_organizations_policy_attachment.this : a.target_id]) == toset(["r-ab12"]) && length(aws_organizations_policy_attachment.this) == 5
    error_message = "All five policies are attached to the organisation root."
  }
  assert {
    condition = { for name, p in aws_organizations_policy.this : name => p.type } == {
      "protect-security-baseline" = "SERVICE_CONTROL_POLICY"
      "guardrails"                = "SERVICE_CONTROL_POLICY"
      "region-restriction"        = "SERVICE_CONTROL_POLICY"
      "data-perimeter"            = "RESOURCE_CONTROL_POLICY"
      "ec2-baseline"              = "DECLARATIVE_POLICY_EC2"
    }
    error_message = "Three SCPs, one RCP, one EC2 declarative policy: the three types the delegation policy allows."
  }
}

run "policies_only_deny" {
  command = apply

  assert {
    condition = alltrue(flatten([
      for name in ["protect-security-baseline", "guardrails", "region-restriction", "data-perimeter"] : [
        for s in jsondecode(local.policies[name].content).Statement : s.Effect == "Deny"
      ]
    ]))
    error_message = "The guardrails only deny; FullAWSAccess (SCP) and RCPFullAWSAccess still grant."
  }
  assert {
    condition     = alltrue([for s in jsondecode(local.data_perimeter).Statement : s.Principal == "*"])
    error_message = "RCP statements name Principal \"*\" (RCPs accept nothing else)."
  }
}

run "baseline_exemptions_are_exact" {
  command = apply

  assert {
    condition = alltrue([
      for s in jsondecode(local.protect_security_baseline).Statement :
      toset(s.Condition.ArnNotLike["aws:PrincipalArn"]) == toset([
        "arn:aws:iam::*:role/terraform/*",
        "arn:aws:iam::*:role/stacksets-exec-*",
        "arn:aws:iam::*:role/OrganizationAccountAccessRole",
      ])
    ])
    error_message = "Only the baseline's Terraform roles, the StackSets execution roles and the break-glass role are exempt."
  }
  assert {
    condition = contains(
      [for s in jsondecode(local.protect_security_baseline).Statement : s.Resource if s.Sid == "ProtectBaselineIdentities"][0],
      "arn:aws:iam::*:role/terraform/*"
    ) && contains([for s in jsondecode(local.protect_security_baseline).Statement : s.Action if s.Sid == "ProtectBaselineIdentities"][0], "iam:CreateRole")
    error_message = "Nobody else may create a role under /terraform/, or the exemption could be claimed."
  }
  assert {
    condition = toset([for s in jsondecode(local.protect_security_baseline).Statement : s.Resource if s.Sid == "ProtectLogArchiveBuckets"][0]) == toset([
      "arn:aws:s3:::org-audit-archive-333333333333", "arn:aws:s3:::org-config-history-333333333333",
    ])
    error_message = "Both log buckets are protected."
  }
  assert {
    condition = alltrue([
      for service in ["cloudtrail", "config", "guardduty", "securityhub", "access-analyzer", "inspector2"] :
      anytrue([for a in [for s in jsondecode(local.protect_security_baseline).Statement : s.Action if s.Sid == "ProtectSecurityServices"][0] : startswith(a, "${service}:")])
    ])
    error_message = "Every security service of the baseline is protected."
  }
}

run "guardrails" {
  command = apply

  assert {
    condition = [
      for s in jsondecode(local.guardrails).Statement : s.Condition.StringNotEquals["ec2:MetadataHttpTokens"] if s.Sid == "RequireImdsV2"
    ] == ["required"]
    error_message = "Instances launch with IMDSv2 required."
  }
  assert {
    condition = [
      for s in jsondecode(local.guardrails).Statement : [s.Resource, s.Condition.Bool["ec2:Encrypted"]] if s.Sid == "RequireEncryptedVolumes"
    ] == [["arn:aws:ec2:*:*:volume/*", "false"]]
    error_message = "No unencrypted volume, whatever the account's EBS default."
  }
  assert {
    condition     = toset([for s in jsondecode(local.guardrails).Statement : s.Action if s.Sid == "NoLongLivedCredentials"][0]) == toset(["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile"])
    error_message = "No IAM users, passwords or access keys."
  }
  assert {
    condition     = [for s in jsondecode(local.guardrails).Statement : can(s.Condition) if s.Sid == "StayInTheOrganization"] == [false]
    error_message = "Nobody, not even the break-glass role, takes an account out of the organisation."
  }
}

run "one_region_plus_global_services" {
  command = apply

  assert {
    condition     = jsondecode(local.region_restriction).Statement[0].Condition.StringNotEquals["aws:RequestedRegion"] == ["ca-central-1"]
    error_message = "Every region but the home region is denied."
  }
  assert {
    condition = alltrue([
      for a in ["iam:*", "sts:*", "organizations:*", "route53:*", "cloudfront:*", "support:*"] :
      contains(jsondecode(local.region_restriction).Statement[0].NotAction, a)
    ])
    error_message = "Global services stay reachable (their endpoints are in us-east-1)."
  }
  assert {
    condition = !anytrue([
      for a in jsondecode(local.region_restriction).Statement[0].NotAction : contains(["ec2:*", "s3:*", "lambda:*", "rds:*", "kms:*"], a)
    ])
    error_message = "No regional service may be exempted wholesale."
  }
}

run "data_perimeter" {
  command = apply

  assert {
    condition = [
      for s in jsondecode(local.data_perimeter).Statement : s.Condition.StringNotEqualsIfExists if s.Sid == "EnforceOrgIdentities"
      ] == [{
        "aws:PrincipalOrgID"                  = "o-exampleorg1"
        "aws:ResourceTag/dp:exclude:identity" = "true"
    }]
    error_message = "Only the organisation's identities, or a resource deliberately tagged as shared."
  }
  assert {
    condition = [
      for s in jsondecode(local.data_perimeter).Statement : s.Condition.StringNotEqualsIfExists["aws:SourceOrgID"] if s.Sid == "EnforceConfusedDeputyProtection"
    ] == ["o-exampleorg1"]
    error_message = "AWS services acting for another organisation are denied."
  }
  assert {
    condition     = contains([for s in jsondecode(local.data_perimeter).Statement : s.Sid], "EnforceSecureTransport")
    error_message = "Data is reached over TLS only."
  }
}

run "trusted_external_accounts_are_added" {
  command = apply

  variables {
    trusted_external_accounts = ["999999999999"]
  }

  assert {
    condition = [
      for s in jsondecode(local.data_perimeter).Statement : s.Condition.StringNotEqualsIfExists["aws:PrincipalAccount"] if s.Sid == "EnforceOrgIdentities"
    ] == [["999999999999"]]
    error_message = "A trusted account is named explicitly."
  }
  assert {
    condition     = length(local.data_perimeter) <= 5120
    error_message = "The RCP still fits."
  }
}

run "ec2_baseline" {
  command = apply

  assert {
    condition = (
      jsondecode(local.ec2_baseline).ec2_attributes.image_block_public_access.state["@@assign"] == "block_new_sharing" &&
      jsondecode(local.ec2_baseline).ec2_attributes.snapshot_block_public_access.state["@@assign"] == "block_all_sharing"
    )
    error_message = "No public AMIs or EBS snapshots."
  }
}

run "gradual_rollout_to_a_test_ou" {
  command = apply

  variables {
    policy_targets = ["ou-ab12-11111111"]
  }

  assert {
    condition     = toset([for a in aws_organizations_policy_attachment.this : a.target_id]) == toset(["ou-ab12-11111111"]) && length(aws_organizations_policy_attachment.this) == 5
    error_message = "Every policy goes to the named OU, and not to the root."
  }
}

run "rejects_bad_external_account" {
  command = plan

  variables {
    trusted_external_accounts = ["partner"]
  }

  expect_failures = [var.trusted_external_accounts]
}
