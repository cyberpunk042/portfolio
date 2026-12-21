# terraform test, against mock providers: no AWS credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:ca-central-1:111122223333:key/00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
    }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:ca-central-1:111122223333:security-alerts" }
  }
  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:ca-central-1:111122223333:rule/mock" }
  }
  mock_resource "aws_cloudtrail" {
    defaults = { arn = "arn:aws:cloudtrail:ca-central-1:111122223333:trail/account-trail" }
  }
  mock_resource "aws_iam_service_linked_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig" }
  }
}

# Two buckets, so each gets its own name.
override_resource {
  target = aws_s3_bucket.archive
  values = { id = "audit-archive-111122223333", arn = "arn:aws:s3:::audit-archive-111122223333" }
}

override_resource {
  target = aws_s3_bucket.config
  values = { id = "config-history-111122223333", arn = "arn:aws:s3:::config-history-111122223333" }
}

override_resource {
  target = aws_s3_bucket.access_logs
  values = { id = "s3-access-logs-111122223333", arn = "arn:aws:s3:::s3-access-logs-111122223333" }
}

variables {
  account_id         = "111122223333"
  region             = "ca-central-1"
  alert_emails       = ["security@example.com", "oncall@example.com"]
  monthly_budget_usd = 2000
  security_contact = {
    name  = "Security team"
    title = "Security contact"
    email = "security@example.com"
    phone = "+1-555-0100"
  }
}

run "trail_covers_every_region_and_is_verifiable" {
  command = apply

  assert {
    condition     = aws_cloudtrail.account.is_multi_region_trail && aws_cloudtrail.account.include_global_service_events
    error_message = "The trail must record every region and global services (IAM, STS, sign-in)."
  }
  assert {
    condition     = aws_cloudtrail.account.enable_log_file_validation && aws_cloudtrail.account.kms_key_id == aws_kms_key.baseline.arn
    error_message = "Log files must be signed (digest files) and encrypted with the baseline key."
  }
  assert {
    condition     = aws_cloudtrail.account.s3_bucket_name == aws_s3_bucket.archive.id
    error_message = "The trail must write to the Object Lock archive."
  }
}

run "archive_is_locked" {
  command = apply

  assert {
    condition     = aws_s3_bucket.archive.object_lock_enabled
    error_message = "Object Lock can only be enabled when the bucket is created; it must be on."
  }
  assert {
    condition = (
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].mode == "GOVERNANCE" &&
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days == 365
    )
    error_message = "Every new log is locked for a year by default."
  }
  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.archive.rule[0].expiration[0].days >= aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days
    error_message = "Logs must not be set to expire before their lock."
  }
  assert {
    condition = [
      for s in jsondecode(local.archive_bucket_policy).Statement : s if s.Sid == "CloudTrailWrite"
      ][0].Resource == "arn:aws:s3:::audit-archive-111122223333/AWSLogs/111122223333/*" && [
      for s in jsondecode(local.archive_bucket_policy).Statement : s if s.Sid == "CloudTrailWrite"
    ][0].Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:ca-central-1:111122223333:trail/account-trail"
    error_message = "CloudTrail may write this account's prefix, for this trail only."
  }
  assert {
    condition = alltrue([
      for policy in [local.archive_bucket_policy, local.config_bucket_policy] : anytrue([
        for s in jsondecode(policy).Statement : s.Effect == "Deny" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
      ])
    ])
    error_message = "Both log buckets must refuse requests without TLS."
  }
}

run "compliance_mode" {
  command = apply

  variables {
    log_lock = { mode = "COMPLIANCE", days = 365 }
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].mode == "COMPLIANCE"
    error_message = "COMPLIANCE mode must reach the bucket."
  }
}

run "config_records_everything_outside_the_lock" {
  command = apply

  assert {
    condition = (
      aws_config_configuration_recorder.this.recording_group[0].all_supported &&
      aws_config_configuration_recorder.this.recording_group[0].include_global_resource_types &&
      aws_config_configuration_recorder_status.this.is_enabled
    )
    error_message = "Config must record every supported type, global ones included, and be running."
  }
  assert {
    # AWS Config cannot deliver to a bucket whose Object Lock has a default
    # retention: pointing it at the archive would fail on the first apply.
    condition     = aws_config_delivery_channel.this.s3_bucket_name == aws_s3_bucket.config.id && aws_s3_bucket.config.object_lock_enabled != true
    error_message = "Config delivers to its own bucket, without Object Lock."
  }
  assert {
    condition     = aws_config_delivery_channel.this.s3_kms_key_arn == aws_kms_key.baseline.arn
    error_message = "Config history must be encrypted with the baseline key."
  }
  assert {
    condition = [
      for s in jsondecode(local.config_bucket_policy).Statement : s if s.Sid == "ConfigWrite"
    ][0].Resource == "arn:aws:s3:::config-history-111122223333/AWSLogs/111122223333/Config/*"
    error_message = "Config may write this account's prefix only."
  }
}

run "reads_of_the_audit_logs_are_recorded" {
  command = apply

  assert {
    condition = (
      aws_s3_bucket_logging.archive.bucket == "audit-archive-111122223333" &&
      aws_s3_bucket_logging.archive.target_bucket == "s3-access-logs-111122223333" &&
      aws_s3_bucket_logging.archive.target_prefix == "audit-archive-111122223333/" &&
      aws_s3_bucket_logging.config.bucket == "config-history-111122223333" &&
      aws_s3_bucket_logging.config.target_bucket == "s3-access-logs-111122223333" &&
      aws_s3_bucket_logging.config.target_prefix == "config-history-111122223333/"
    )
    error_message = "The archive and the Config history log their requests to the access-log bucket, each under its own prefix."
  }

  assert {
    condition = (
      one([for s in jsondecode(local.access_logs_policy).Statement : s if s.Sid == "S3ServerAccessLogs"]) == {
        Sid       = "S3ServerAccessLogs"
        Effect    = "Allow"
        Principal = { Service = "logging.s3.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource = [
          "arn:aws:s3:::s3-access-logs-111122223333/audit-archive-111122223333/*",
          "arn:aws:s3:::s3-access-logs-111122223333/config-history-111122223333/*",
        ]
        Condition = {
          ArnLike      = { "aws:SourceArn" = ["arn:aws:s3:::audit-archive-111122223333", "arn:aws:s3:::config-history-111122223333"] }
          StringEquals = { "aws:SourceAccount" = "111122223333" }
        }
      }
    )
    error_message = "Only S3's log delivery, for this account's two audit buckets, may write, and only under their prefixes."
  }

  assert {
    condition     = one([for s in jsondecode(local.access_logs_policy).Statement : s if s.Sid == "DenyInsecureTransport"]).Condition.Bool["aws:SecureTransport"] == "false"
    error_message = "The access-log bucket refuses requests without TLS."
  }

  assert {
    condition = (
      one(one(aws_s3_bucket_server_side_encryption_configuration.access_logs.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256" &&
      one(aws_s3_bucket_ownership_controls.access_logs.rule).object_ownership == "BucketOwnerEnforced" &&
      aws_s3_bucket_public_access_block.access_logs.restrict_public_buckets
    )
    error_message = "SSE-S3 (log delivery cannot use SSE-KMS), ACLs disabled, no public access."
  }

  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.access_logs.rule).expiration[0].days == var.log_retention_days
    error_message = "The access logs are kept as long as the logs they describe."
  }

  assert {
    condition     = aws_s3_bucket.access_logs.object_lock_enabled != true
    error_message = "No Object Lock on the access-log bucket: AWS refuses a destination with a default retention period."
  }
}

run "key_is_usable_by_named_services_only" {
  command = apply

  assert {
    condition = toset(flatten([
      for s in jsondecode(local.key_policy).Statement : [s.Principal.Service] if can(s.Principal.Service)
    ])) == toset(["cloudtrail.amazonaws.com", "config.amazonaws.com", "events.amazonaws.com"])
    error_message = "Only CloudTrail, Config and EventBridge may use the key as services."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.key_policy).Statement : can(s.Condition) if can(s.Principal.Service)
    ])
    error_message = "Every service grant must be conditioned on this account or its trail."
  }
}

run "standards_and_scanners" {
  command = apply

  assert {
    condition = toset([for s in aws_securityhub_standards_subscription.this : s.standards_arn]) == toset([
      "arn:aws:securityhub:ca-central-1::standards/aws-foundational-security-best-practices/v/1.0.0",
      "arn:aws:securityhub:ca-central-1::standards/cis-aws-foundations-benchmark/v/3.0.0",
    ])
    error_message = "AWS Foundational Security Best Practices and CIS 3.0 by default."
  }
  assert {
    condition     = !aws_securityhub_account.this.enable_default_standards && aws_securityhub_account.this.control_finding_generator == "SECURITY_CONTROL"
    error_message = "Standards are chosen explicitly, with one finding per control."
  }
  assert {
    condition     = aws_inspector2_enabler.this.resource_types == toset(["EC2", "ECR", "LAMBDA"]) && aws_inspector2_enabler.this.account_ids == toset(["111122223333"])
    error_message = "Inspector scans instances, images and functions of this account."
  }
  assert {
    condition = (
      aws_accessanalyzer_analyzer.external.type == "ACCOUNT" &&
      aws_accessanalyzer_analyzer.unused[0].type == "ACCOUNT_UNUSED_ACCESS" &&
      aws_accessanalyzer_analyzer.unused[0].configuration[0].unused_access[0].unused_access_age == 90
    )
    error_message = "External access and 90 days of unused access are analysed."
  }
}

run "runtime_monitoring_manages_its_agents" {
  command = apply

  assert {
    condition = aws_guardduty_detector_feature.this["RUNTIME_MONITORING"].status == "ENABLED" && {
      for c in aws_guardduty_detector_feature.this["RUNTIME_MONITORING"].additional_configuration : c.name => c.status
      } == {
      EKS_ADDON_MANAGEMENT         = "ENABLED"
      ECS_FARGATE_AGENT_MANAGEMENT = "ENABLED"
      EC2_AGENT_MANAGEMENT         = "ENABLED"
    }
    error_message = "Runtime Monitoring is on, with GuardDuty managing its agents on EKS, ECS Fargate and EC2."
  }
  assert {
    condition     = alltrue([for name, f in aws_guardduty_detector_feature.this : length(f.additional_configuration) == 0 if name != "RUNTIME_MONITORING"])
    error_message = "Agent settings belong to Runtime Monitoring only."
  }
  assert {
    condition     = length(aws_guardduty_detector_feature.this) == 8 && aws_guardduty_detector_feature.this["AI_PROTECTION"].status == "ENABLED" && aws_guardduty_detector_feature.this["AI_ANALYST"].status == "DISABLED"
    error_message = "All eight plans are managed: AI Protection on, AI Analyst (preview) off."
  }
}

run "findings_reach_people" {
  command = apply

  assert {
    condition = jsondecode(local.alert_patterns["securityhub-findings"]) == {
      source        = ["aws.securityhub"]
      "detail-type" = ["Security Hub Findings - Imported"]
      detail = {
        findings = {
          Severity    = { Label = ["CRITICAL", "HIGH"] }
          Workflow    = { Status = ["NEW"] }
          RecordState = ["ACTIVE"]
        }
      }
    }
    error_message = "New, active High and Critical findings from every Security Hub source are e-mailed."
  }
  assert {
    condition     = jsondecode(local.alert_patterns["root-credential-use"]).detail.type[0].prefix == "Policy:IAMUser/RootCredentialUsage"
    error_message = "Root credential use is e-mailed whatever its severity."
  }
  assert {
    condition     = length(aws_cloudwatch_event_target.alerts) == 2 && alltrue([for t in aws_cloudwatch_event_target.alerts : t.arn == aws_sns_topic.alerts.arn])
    error_message = "Both rules publish to the alerts topic."
  }
  assert {
    condition     = toset([for s in aws_sns_topic_subscription.email : s.endpoint]) == toset(["security@example.com", "oncall@example.com"])
    error_message = "Every alert address is subscribed."
  }
  assert {
    condition     = aws_sns_topic.alerts.kms_master_key_id == aws_kms_key.baseline.arn
    error_message = "The topic is encrypted with a key EventBridge may use."
  }
}

run "unused_access_can_be_turned_off" {
  command = plan

  variables {
    unused_access_days = null
  }

  assert {
    condition     = length(aws_accessanalyzer_analyzer.unused) == 0
    error_message = "null turns the paid unused-access analyzer off."
  }
}

run "account_defaults" {
  command = apply

  assert {
    condition = (
      aws_s3_account_public_access_block.this.block_public_acls && aws_s3_account_public_access_block.this.block_public_policy &&
      aws_s3_account_public_access_block.this.ignore_public_acls && aws_s3_account_public_access_block.this.restrict_public_buckets
    )
    error_message = "All four S3 Block Public Access settings must be on for the account."
  }
  assert {
    condition     = aws_ec2_instance_metadata_defaults.this.http_tokens == "required" && aws_ebs_encryption_by_default.this.enabled
    error_message = "New instances require IMDSv2 and volumes are encrypted."
  }
  assert {
    condition     = aws_ebs_snapshot_block_public_access.this.state == "block-all-sharing" && aws_account_alternate_contact.security.alternate_contact_type == "SECURITY"
    error_message = "Snapshots are never public, and AWS has a security contact."
  }
}

run "names_contract" {
  command = plan

  # Same map as bootstrap/tests/bootstrap.tftest.hcl asserts:
  # terraform-apply-account is scoped to these names.
  assert {
    condition = local.names == {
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
    error_message = "A renamed resource falls outside terraform-apply-account's permissions; change bootstrap/locals.tf too."
  }
}

run "rejects_a_lock_longer_than_retention" {
  command = plan

  variables {
    log_lock = { mode = "COMPLIANCE", days = 500 }
  }

  expect_failures = [var.log_lock]
}

run "rejects_a_short_retention" {
  command = plan

  variables {
    log_retention_days = 90
  }

  expect_failures = [var.log_retention_days]
}

run "rejects_eks_only_runtime_monitoring" {
  command = plan

  variables {
    guardduty_features = { EKS_RUNTIME_MONITORING = "ENABLED", RUNTIME_MONITORING = "ENABLED" }
  }

  expect_failures = [var.guardduty_features]
}
