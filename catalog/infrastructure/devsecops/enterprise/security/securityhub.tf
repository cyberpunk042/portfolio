# Security Hub CSPM, centrally configured: one policy, set here, decides for
# every account (management included) that Security Hub is on and which
# standards it checks. Member accounts cannot change it; accounts that join
# the organisation get it automatically. GuardDuty, Inspector and Access
# Analyzer findings from every account arrive here.

# Central configuration needs an aggregation region. The region-restriction
# SCP (../organization) allows one region only, so nothing is linked; a
# second region would be linked here (README §10).
resource "aws_securityhub_finding_aggregator" "this" {
  linking_mode = "NO_REGIONS"
}

resource "aws_securityhub_organization_configuration" "this" {
  # Required by central configuration: the policy below enables accounts,
  # not auto-enable, and it chooses the standards.
  auto_enable           = false
  auto_enable_standards = "NONE"

  organization_configuration {
    configuration_type = "CENTRAL"
  }

  depends_on = [aws_securityhub_finding_aggregator.this]
}

resource "aws_securityhub_configuration_policy" "baseline" {
  name        = "organization-baseline"
  description = "Security Hub on in every account, with ${join(" and ", sort(var.securityhub_standards))}."

  configuration_policy {
    service_enabled       = true
    enabled_standard_arns = [for s in sort(var.securityhub_standards) : "arn:${local.partition}:securityhub:${var.region}::standards/${s}"]

    # Every control of the chosen standards, including those AWS adds.
    security_controls_configuration {
      disabled_control_identifiers = []
    }
  }

  depends_on = [aws_securityhub_organization_configuration.this]
}

# On the root: every account, now and later.
resource "aws_securityhub_configuration_policy_association" "root" {
  target_id = local.root_id
  policy_id = aws_securityhub_configuration_policy.baseline.id
}
