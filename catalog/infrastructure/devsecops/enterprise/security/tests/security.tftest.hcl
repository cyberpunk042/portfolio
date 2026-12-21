# terraform test, against a mock provider: no AWS credentials.
mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_organizations_organization" {
    defaults = {
      roots                = [{ id = "r-ab12", arn = "arn:aws:organizations::111111111111:root/o-exampleorg1/r-ab12", name = "Root", policy_types = [] }]
      master_account_email = "aws-management@example.com"
      accounts = [
        { id = "111111111111", state = "ACTIVE", arn = "", email = "", joined_method = "", joined_timestamp = "", name = "management", status = "ACTIVE" },
        { id = "222222222222", state = "ACTIVE", arn = "", email = "", joined_method = "", joined_timestamp = "", name = "security", status = "ACTIVE" },
        { id = "333333333333", state = "ACTIVE", arn = "", email = "", joined_method = "", joined_timestamp = "", name = "log-archive", status = "ACTIVE" },
        { id = "444444444444", state = "SUSPENDED", arn = "", email = "", joined_method = "", joined_timestamp = "", name = "closed", status = "SUSPENDED" },
      ]
    }
  }
  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:ca-central-1:222222222222:key/22222222-2222-2222-2222-222222222222"
      key_id = "22222222-2222-2222-2222-222222222222"
    }
  }
  mock_resource "aws_securityhub_configuration_policy" {
    defaults = { id = "a1b2c3d4-5678-90ab-cdef-111122223333" }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:ca-central-1:222222222222:security-alerts" }
  }
  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:ca-central-1:222222222222:rule/mock" }
  }
}

variables {
  accounts = {
    management  = "111111111111"
    security    = "222222222222"
    log_archive = "333333333333"
  }
  region       = "ca-central-1"
  log_key_id   = "11111111-1111-1111-1111-111111111111"
  alert_emails = ["security@example.com"]
}

run "names_contract" {
  command = plan

  # The part of bootstrap's map this root uses (bootstrap/tests).
  assert {
    condition = local.names == {
      config_bucket          = "org-config-history-333333333333"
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
    error_message = "terraform-apply-security is scoped to these names; change bootstrap/locals.tf too."
  }
}

run "guardduty_covers_every_account" {
  command = apply

  assert {
    condition     = aws_guardduty_organization_configuration.this.auto_enable_organization_members == "ALL"
    error_message = "GuardDuty must be enabled in every existing and new account."
  }
  assert {
    condition     = alltrue([for f in aws_guardduty_organization_configuration_feature.this : f.auto_enable == "ALL"])
    error_message = "Every protection plan applies to every account by default."
  }
  assert {
    condition     = contains(keys(aws_guardduty_organization_configuration_feature.this), "AI_PROTECTION") && length(aws_guardduty_organization_configuration_feature.this) == 7
    error_message = "All seven organisation-wide plans are named, AI Protection included."
  }
  assert {
    condition = toset([
      for c in aws_guardduty_organization_configuration_feature.this["RUNTIME_MONITORING"].additional_configuration : c.name
    ]) == toset(["EKS_ADDON_MANAGEMENT", "ECS_FARGATE_AGENT_MANAGEMENT", "EC2_AGENT_MANAGEMENT"])
    error_message = "GuardDuty manages the runtime agents on every platform."
  }
  assert {
    condition     = alltrue([for f in aws_guardduty_detector_feature.this : f.status == "ENABLED"])
    error_message = "The security account's own detector runs the same plans."
  }
  assert {
    condition     = aws_guardduty_member.management.account_id == "111111111111" && aws_guardduty_member.management.email == "aws-management@example.com" && !aws_guardduty_member.management.invite
    error_message = "The management account is enrolled explicitly, without an invitation."
  }
}

run "securityhub_is_centrally_configured_on_the_root" {
  command = apply

  assert {
    condition = (
      aws_securityhub_organization_configuration.this.organization_configuration[0].configuration_type == "CENTRAL" &&
      !aws_securityhub_organization_configuration.this.auto_enable &&
      aws_securityhub_organization_configuration.this.auto_enable_standards == "NONE"
    )
    error_message = "Security Hub uses central configuration (which requires auto-enable off)."
  }
  assert {
    condition = toset(aws_securityhub_configuration_policy.baseline.configuration_policy[0].enabled_standard_arns) == toset([
      "arn:aws:securityhub:ca-central-1::standards/aws-foundational-security-best-practices/v/1.0.0",
      "arn:aws:securityhub:ca-central-1::standards/cis-aws-foundations-benchmark/v/3.0.0",
    ]) && aws_securityhub_configuration_policy.baseline.configuration_policy[0].service_enabled
    error_message = "The policy turns Security Hub on with FSBP and CIS 3.0."
  }
  assert {
    condition     = aws_securityhub_configuration_policy_association.root.target_id == "r-ab12"
    error_message = "The policy is associated with the organisation root: every account, now and later."
  }
  assert {
    condition     = length(aws_securityhub_configuration_policy.baseline.configuration_policy[0].security_controls_configuration[0].disabled_control_identifiers) == 0
    error_message = "No control is disabled organisation-wide."
  }
}

run "inspector_scans_every_active_account" {
  command = apply

  assert {
    condition     = toset(aws_inspector2_enabler.organization.account_ids) == toset(["111111111111", "222222222222", "333333333333"])
    error_message = "Every active account, the management account included; a suspended account is skipped."
  }
  assert {
    condition = (
      aws_inspector2_organization_configuration.this.auto_enable[0].ec2 &&
      aws_inspector2_organization_configuration.this.auto_enable[0].ecr &&
      aws_inspector2_organization_configuration.this.auto_enable[0].lambda &&
      !aws_inspector2_organization_configuration.this.auto_enable[0].lambda_code
    )
    error_message = "New accounts get the same scans as existing ones."
  }
}

run "access_analysis_spans_the_organisation" {
  command = apply

  assert {
    condition     = aws_accessanalyzer_analyzer.external.type == "ORGANIZATION" && aws_accessanalyzer_analyzer.unused[0].type == "ORGANIZATION_UNUSED_ACCESS"
    error_message = "Both analyzers take the organisation as their zone of trust."
  }
}

run "config_records_every_member_account" {
  command = apply

  assert {
    condition = (
      aws_cloudformation_stack_set.config_recorder.permission_model == "SERVICE_MANAGED" &&
      aws_cloudformation_stack_set.config_recorder.call_as == "DELEGATED_ADMIN" &&
      aws_cloudformation_stack_set.config_recorder.auto_deployment[0].enabled
    )
    error_message = "A service-managed StackSet, run as delegated administrator, deploying to accounts as they join."
  }
  assert {
    condition     = toset(aws_cloudformation_stack_set_instance.config_recorder.deployment_targets[0].organizational_unit_ids) == toset(["r-ab12"])
    error_message = "The StackSet targets the root: every member account."
  }
  assert {
    condition = aws_cloudformation_stack_set.config_recorder.parameters == tomap({
      RecorderRoleName = "org-config-recorder"
      BucketName       = "org-config-history-333333333333"
      KeyArn           = "arn:aws:kms:ca-central-1:333333333333:key/11111111-1111-1111-1111-111111111111"
    })
    error_message = "Recorders deliver to the log archive's history bucket and key, under the role name its policies admit."
  }
  assert {
    condition = (
      strcontains(aws_cloudformation_stack_set.config_recorder.template_body, "RoleName: !Ref RecorderRoleName") &&
      strcontains(aws_cloudformation_stack_set.config_recorder.template_body, "/AWSLogs/$${AWS::AccountId}/Config/*") &&
      strcontains(aws_cloudformation_stack_set.config_recorder.template_body, "aws:SourceAccount: !Ref AWS::AccountId")
    )
    error_message = "Each recorder role writes its own account's prefix and is assumable by its own account's AWS Config only."
  }
  assert {
    condition     = aws_config_configuration_aggregator.organization.organization_aggregation_source[0].role_arn == "arn:aws:iam::222222222222:role/config-aggregator" && aws_config_configuration_aggregator.organization.organization_aggregation_source[0].all_regions
    error_message = "The aggregator uses bootstrap's role and sees every region."
  }
}

run "findings_reach_people" {
  command = apply

  assert {
    condition     = jsondecode(local.alert_patterns["securityhub-findings"]).detail.findings.Severity.Label == ["CRITICAL", "HIGH"]
    error_message = "High and critical findings from every account are e-mailed."
  }
  assert {
    condition = (
      jsondecode(local.alert_patterns["securityhub-findings"]).detail.findings.Workflow.Status == ["NEW"] &&
      jsondecode(local.alert_patterns["securityhub-findings"]).detail.findings.RecordState == ["ACTIVE"]
    )
    error_message = "Only new, active findings: a finding someone triaged or suppressed stops paging."
  }
  assert {
    condition     = jsondecode(local.alert_patterns["root-credential-use"]).detail.type == [{ prefix = "Policy:IAMUser/RootCredentialUsage" }]
    error_message = "Root credential use is e-mailed whatever its severity."
  }
  assert {
    condition     = aws_sns_topic.alerts.kms_master_key_id == aws_kms_key.alerts.arn
    error_message = "The topic is encrypted with a key EventBridge may use."
  }
  assert {
    condition     = tolist(jsondecode(local.alerts_topic_policy).Statement[0].Condition.ArnEquals["aws:SourceArn"]) == sort([for r in aws_cloudwatch_event_rule.alerts : r.arn])
    error_message = "Only the alert rules may publish."
  }
}

run "rejects_bad_key_id" {
  command = plan

  variables {
    log_key_id = "alias/org-audit-logs"
  }

  expect_failures = [var.log_key_id]
}

run "rejects_lambda_code_alone" {
  command = plan

  variables {
    inspector_resource_types = ["EC2", "LAMBDA_CODE"]
  }

  expect_failures = [var.inspector_resource_types]
}

run "rejects_no_alert_address" {
  command = plan

  variables {
    alert_emails = []
  }

  expect_failures = [var.alert_emails]
}
