# terraform test, against a mock provider: no AWS credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:ca-central-1:333333333333:key/11111111-1111-1111-1111-111111111111"
      key_id = "11111111-1111-1111-1111-111111111111"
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

  # The part of bootstrap's map this root uses (bootstrap/tests).
  assert {
    condition = local.names == {
      trail                = "organization-trail"
      archive_bucket       = "org-audit-archive-333333333333"
      config_bucket        = "org-config-history-333333333333"
      log_key_alias        = "alias/org-audit-logs"
      config_recorder_role = "org-config-recorder"
    }
    error_message = "terraform-apply is scoped to these names; change bootstrap/locals.tf too."
  }
}

run "archive_is_locked_in_compliance_mode" {
  command = apply

  assert {
    condition = (
      aws_s3_bucket.archive.object_lock_enabled &&
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].mode == "COMPLIANCE" &&
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days == 365
    )
    error_message = "The organisation's archive is locked in COMPLIANCE mode by default."
  }
  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.archive.rule[0].expiration).days >= aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days
    error_message = "Logs must not be set to expire before their lock."
  }
}

run "only_the_organisation_trail_writes_the_archive" {
  command = apply

  assert {
    condition = alltrue([
      for s in jsondecode(local.archive_bucket_policy).Statement :
      s.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:ca-central-1:111111111111:trail/organization-trail"
      if try(s.Principal.Service, "") == "cloudtrail.amazonaws.com"
    ])
    error_message = "CloudTrail is limited to the organisation trail, whose ARN is the management account's."
  }
  assert {
    condition = toset(flatten([
      for s in jsondecode(local.archive_bucket_policy).Statement : s.Resource if s.Sid == "CloudTrailWrite"
      ])) == toset([
      "arn:aws:s3:::org-audit-archive-333333333333/AWSLogs/111111111111/*",
      "arn:aws:s3:::org-audit-archive-333333333333/AWSLogs/o-exampleorg1/*",
    ])
    error_message = "The trail writes the management account's prefix and the organisation's, nothing else."
  }
  assert {
    condition = toset([
      for s in jsondecode(local.archive_bucket_policy).Statement : s.Sid
      if s.Effect == "Allow" && anytrue([for a in flatten([s.Action]) : contains(["s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:*"], a)])
    ]) == toset(["CloudTrailWrite"])
    error_message = "Nobody but CloudTrail is granted writes to the archive, and nobody deletes."
  }
}

run "config_history_is_written_by_organisation_roles_only" {
  command = apply

  assert {
    condition = !anytrue([
      for s in jsondecode(local.config_bucket_policy).Statement : try(s.Principal.Service, "") == "config.amazonaws.com"
    ])
    error_message = "AWS Config's service principal cannot be limited to the organisation; only the recorder roles are granted."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.config_bucket_policy).Statement :
      s.Condition.StringEquals["aws:PrincipalOrgID"] == "o-exampleorg1" &&
      s.Condition.ArnLike["aws:PrincipalArn"] == "arn:aws:iam::*:role/org-config-recorder"
      if s.Effect == "Allow" && try(s.Principal.AWS, "") == "*"
    ])
    error_message = "Every grant to any principal requires the organisation and the recorder role's name."
  }
  assert {
    condition = (
      [for s in jsondecode(local.config_bucket_policy).Statement : s.Resource if s.Sid == "ConfigRecordersWriteOwnPrefix"] ==
      ["arn:aws:s3:::org-config-history-333333333333/AWSLogs/$${aws:PrincipalAccount}/Config/*"]
    )
    error_message = "Each recorder writes its own account's prefix only (aws:PrincipalAccount)."
  }
}

run "key_serves_the_trail_and_the_recorders" {
  command = apply

  assert {
    condition = toset([for s in jsondecode(local.key_policy).Statement : s.Sid]) == toset([
      "AccountIamPolicies", "CloudTrailEncryptLogs", "CloudTrailDescribeKey",
      "ConfigRecordersEncryptHistory", "SecurityAccountReadsLogs",
    ])
    error_message = "The key policy grants this account, the organisation trail, the recorder roles and the security account's readers."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.key_policy).Statement :
      can(s.Condition.StringEquals["aws:PrincipalOrgID"]) if try(s.Principal.AWS, "") == "*"
    ])
    error_message = "No grant to any principal without the organisation condition."
  }
  assert {
    condition = [
      for s in jsondecode(local.key_policy).Statement : s.Action if s.Sid == "SecurityAccountReadsLogs"
    ] == [["kms:Decrypt", "kms:DescribeKey"]]
    error_message = "The security account reads logs; it cannot manage the key."
  }
}

run "rejects_lock_longer_than_retention" {
  command = plan

  variables {
    log_lock = { mode = "COMPLIANCE", days = 500 }
  }

  expect_failures = [var.log_lock]
}

run "rejects_short_retention" {
  command = plan

  variables {
    log_retention_days = 90
  }

  expect_failures = [var.log_retention_days]
}
