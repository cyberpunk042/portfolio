data "aws_partition" "current" {}

locals {
  partition        = data.aws_partition.current.partition
  account_id       = var.account_id
  state_bucket_arn = "arn:${local.partition}:s3:::${var.state_bucket}"

  # One root per scope; each has its own apply role, state prefix and
  # GitHub environment (infra-<scope>).
  #   account   the AWS security baseline (../account)
  #   github    the application repository's security settings (../github)
  scopes = toset(["account", "github"])

  # Names of ../account's resources. The account apply role is scoped to
  # these names, so they are a contract between the two roots; a test in
  # each root asserts them.
  account = {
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

  # GitHub's `sub` claim prefix for this repository (docs: "Immutable
  # subject claims"). AWS can only test `sub` and `aud` for GitHub, so the
  # format is an explicit input.
  subject_prefix = (
    var.subject_format == "immutable"
    ? "repo:${var.security_repository.owner}@${var.security_repository.owner_id}/${var.security_repository.name}@${var.security_repository.id}"
    : "repo:${var.security_repository.owner}/${var.security_repository.name}"
  )
}
