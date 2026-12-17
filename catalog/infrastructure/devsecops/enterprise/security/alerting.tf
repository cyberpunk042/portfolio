# Which findings reach a person, from every account: two EventBridge rules
# in the security account, where Security Hub and GuardDuty send the whole
# organisation's findings, into one encrypted topic, e-mailed. Other
# endpoints (chat, paging, a ticketing integration) subscribe to the topic.

resource "aws_sns_topic" "alerts" {
  name              = local.names.alerts_topic
  kms_master_key_id = aws_kms_key.alerts.arn
}

resource "aws_sns_topic_subscription" "email" {
  for_each = toset(var.alert_emails)

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = each.value
}

locals {
  # Kept as locals so the tests can assert the documents AWS receives.
  alert_patterns = {
    # New, active findings of the chosen severities, from every source and
    # account Security Hub aggregates. Once someone sets a finding's
    # workflow status it stops matching.
    (local.names.findings_rule) = jsonencode({
      source        = ["aws.securityhub"]
      "detail-type" = ["Security Hub Findings - Imported"]
      detail = {
        findings = {
          Severity    = { Label = sort(var.alert_severities) }
          Workflow    = { Status = ["NEW"] }
          RecordState = ["ACTIVE"]
        }
      }
    })

    # Any use of root credentials, in any account. GuardDuty rates it Low,
    # so the severity rule would miss it; with root credentials managed
    # centrally (bootstrap), it should never happen.
    (local.names.root_rule) = jsonencode({
      source        = ["aws.guardduty"]
      "detail-type" = ["GuardDuty Finding"]
      detail        = { type = [{ prefix = "Policy:IAMUser/RootCredentialUsage" }] }
    })
  }

  alert_descriptions = {
    (local.names.findings_rule) = "New active Security Hub findings (${join(", ", sort(var.alert_severities))}) from every account to the security-alerts topic."
    (local.names.root_rule)     = "Root credential use in any account (GuardDuty), whatever its severity, to the security-alerts topic."
  }

  alerts_topic_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AlertRulesOnly"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.alerts.arn
      Condition = { ArnEquals = { "aws:SourceArn" = sort([for rule in aws_cloudwatch_event_rule.alerts : rule.arn]) } }
    }]
  })
}

resource "aws_cloudwatch_event_rule" "alerts" {
  for_each = local.alert_patterns

  name          = each.key
  description   = local.alert_descriptions[each.key]
  event_pattern = each.value
}

resource "aws_cloudwatch_event_target" "alerts" {
  for_each = aws_cloudwatch_event_rule.alerts

  rule = each.value.name
  arn  = aws_sns_topic.alerts.arn
}

resource "aws_sns_topic_policy" "alerts" {
  arn    = aws_sns_topic.alerts.arn
  policy = local.alerts_topic_policy
}
