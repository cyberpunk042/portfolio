data "aws_partition" "current" {}

locals {
  partition = data.aws_partition.current.partition

  default_tags = {
    managed-by = "terraform"
    stack      = "devsecops-enterprise"
    root       = "bootstrap"
  }

  state_bucket_arn = "arn:${local.partition}:s3:::${var.state_bucket}"

  # One root per scope; each has its own apply role, state prefix and
  # GitHub environment (infra-<scope>).
  #   log-archive    the log-archive account's buckets and key
  #   security       organisation-wide security services (delegated admin)
  #   organization   SCPs, RCPs, declarative policies (delegated policy admin)
  #   github         the GitHub organisation's guardrails
  scopes = toset(["log-archive", "security", "organization", "github"])

  # Names shared by every root. The apply roles are scoped to them, so they
  # are a contract; a test in each root asserts the part it uses.
  names = {
    trail                  = "organization-trail"
    archive_bucket         = "org-audit-archive-${var.accounts.log_archive}"
    config_bucket          = "org-config-history-${var.accounts.log_archive}"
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

  subject_prefix = (
    var.subject_format == "immutable"
    ? "repo:${var.security_repository.owner}@${var.security_repository.owner_id}/${var.security_repository.name}@${var.security_repository.id}"
    : "repo:${var.security_repository.owner}/${var.security_repository.name}"
  )
}
