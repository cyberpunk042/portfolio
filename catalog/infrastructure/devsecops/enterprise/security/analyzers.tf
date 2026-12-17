# IAM Access Analyzer with the organisation as its zone of trust: a bucket,
# role, key or snapshot shared outside the organisation is a finding, in any
# account. Free.
resource "aws_accessanalyzer_analyzer" "external" {
  analyzer_name = local.names.analyzer
  type          = "ORGANIZATION"
}

# Roles, users, access keys, passwords and permissions not used for
# unused_access_days, in every account. Billed per role and user analysed.
resource "aws_accessanalyzer_analyzer" "unused" {
  count = var.unused_access_days == null ? 0 : 1

  analyzer_name = local.names.unused_analyzer
  type          = "ORGANIZATION_UNUSED_ACCESS"

  configuration {
    unused_access {
      unused_access_age = var.unused_access_days
    }
  }
}
