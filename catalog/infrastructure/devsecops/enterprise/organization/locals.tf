data "aws_partition" "current" {}

locals {
  # The names the protection policy guards (bootstrap/locals.tf); the tests
  # of both roots assert the same names.
  names = {
    archive_bucket         = "org-audit-archive-${var.accounts.log_archive}"
    config_bucket          = "org-config-history-${var.accounts.log_archive}"
    log_key_alias          = "alias/org-audit-logs"
    config_aggregator_role = "config-aggregator"
    config_recorder_role   = "org-config-recorder"
  }
}
