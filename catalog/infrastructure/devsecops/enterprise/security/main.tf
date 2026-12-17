data "aws_partition" "current" {}

# Readable from the security account as a delegated administrator
# (bootstrap's delegation policy): the root and every account.
data "aws_organizations_organization" "this" {}

locals {
  partition = data.aws_partition.current.partition

  # The names terraform-apply-security is scoped to (bootstrap/locals.tf).
  # Renaming one here without bootstrap makes the apply fail with
  # AccessDenied; the tests of both roots assert the same names.
  names = {
    config_bucket          = "org-config-history-${var.accounts.log_archive}"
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

  root_id = data.aws_organizations_organization.this.roots[0].id

  active_accounts = sort([for a in data.aws_organizations_organization.this.accounts : a.id if a.state == "ACTIVE"])

  log_key_arn = "arn:${local.partition}:kms:${var.region}:${var.accounts.log_archive}:key/${var.log_key_id}"
}
