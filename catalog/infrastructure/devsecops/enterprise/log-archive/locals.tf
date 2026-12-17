data "aws_partition" "current" {}

locals {
  partition = data.aws_partition.current.partition

  # The names the apply roles are scoped to (bootstrap/locals.tf). Renaming
  # one here without bootstrap makes the apply fail with AccessDenied; the
  # tests of both roots assert the same names.
  names = {
    trail                = "organization-trail"
    archive_bucket       = "org-audit-archive-${var.accounts.log_archive}"
    config_bucket        = "org-config-history-${var.accounts.log_archive}"
    log_key_alias        = "alias/org-audit-logs"
    config_recorder_role = "org-config-recorder"
  }

  # The organisation trail, created in the management account by bootstrap
  # (bootstrap/trail.tf): the ARN CloudTrail presents as aws:SourceArn.
  trail_arn = "arn:${local.partition}:cloudtrail:${var.region}:${var.accounts.management}:trail/${local.names.trail}"

  archive_bucket_arn = "arn:${local.partition}:s3:::${local.names.archive_bucket}"
  config_bucket_arn  = "arn:${local.partition}:s3:::${local.names.config_bucket}"

  # Every account's Config recorder role. AWS Config's own service principal
  # cannot be limited to an organisation, its roles can (AWS Config
  # Developer Guide, "Permissions for the Amazon S3 Bucket"): the StackSet
  # (../security/config.tf) and bootstrap create this role in every account.
  config_recorders = {
    StringEquals = { "aws:PrincipalOrgID" = var.organization_id }
    ArnLike      = { "aws:PrincipalArn" = "arn:${local.partition}:iam::*:role/${local.names.config_recorder_role}" }
  }
}
