data "aws_partition" "current" {}

locals {
  partition  = data.aws_partition.current.partition
  account_id = var.account_id

  # The names terraform-apply-account is scoped to (bootstrap/locals.tf).
  # Renaming one here without bootstrap makes the apply fail with
  # AccessDenied; the tests of both roots assert the same names.
  names = {
    trail           = "account-trail"
    archive_bucket  = "audit-archive-${var.account_id}"
    config_bucket   = "config-history-${var.account_id}"
    access_logs     = "s3-access-logs-${var.account_id}"
    key_alias       = "alias/security-baseline"
    alerts_topic    = "security-alerts"
    findings_rule   = "securityhub-findings"
    root_rule       = "root-credential-use"
    analyzer        = "account-analyzer"
    unused_analyzer = "unused-access-analyzer"
    budget          = "monthly-cost"
  }

  trail_arn          = "arn:${local.partition}:cloudtrail:${var.region}:${local.account_id}:trail/${local.names.trail}"
  archive_bucket_arn = "arn:${local.partition}:s3:::${local.names.archive_bucket}"
  config_bucket_arn  = "arn:${local.partition}:s3:::${local.names.config_bucket}"
  access_logs_arn    = "arn:${local.partition}:s3:::${local.names.access_logs}"
}
