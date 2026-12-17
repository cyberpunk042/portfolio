# Security Hub CSPM: one list of findings for the account, and continuous
# checks against published standards. GuardDuty, Inspector and Access
# Analyzer send their findings here on their own once it is enabled, so
# alerting.tf routes from one place.
resource "aws_securityhub_account" "this" {
  # The defaults include CIS v1.2.0, superseded; the standards are chosen
  # below instead.
  enable_default_standards = false
  # One finding per control, even when several standards share it.
  control_finding_generator = "SECURITY_CONTROL"
  # Controls AWS adds to a subscribed standard are evaluated automatically.
  auto_enable_controls = true
}

resource "aws_securityhub_standards_subscription" "this" {
  for_each = var.securityhub_standards

  standards_arn = "arn:${local.partition}:securityhub:${var.region}::standards/${each.key}"

  # Controls are evaluated on AWS Config's records.
  depends_on = [aws_securityhub_account.this, aws_config_configuration_recorder_status.this]
}
