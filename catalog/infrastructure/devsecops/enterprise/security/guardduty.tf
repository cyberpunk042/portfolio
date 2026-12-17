# GuardDuty for the whole organisation, run from the security account:
# every existing and new account gets a detector and the protection plans
# below, and every finding arrives here.

resource "aws_guardduty_detector" "this" {
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
}

resource "aws_guardduty_organization_configuration" "this" {
  detector_id                      = aws_guardduty_detector.this.id
  auto_enable_organization_members = "ALL"
}

# Each plan for the member accounts...
resource "aws_guardduty_organization_configuration_feature" "this" {
  for_each = var.guardduty_features

  detector_id = aws_guardduty_detector.this.id
  name        = each.key
  auto_enable = each.value

  dynamic "additional_configuration" {
    for_each = each.key == "RUNTIME_MONITORING" ? var.runtime_agent_management : {}
    content {
      name        = additional_configuration.key
      auto_enable = additional_configuration.value
    }
  }

  depends_on = [aws_guardduty_organization_configuration.this]
}

# ...and the same plans for the security account's own detector, which the
# organisation configuration does not cover.
resource "aws_guardduty_detector_feature" "this" {
  for_each = var.guardduty_features

  detector_id = aws_guardduty_detector.this.id
  name        = each.key
  status      = each.value == "NONE" ? "DISABLED" : "ENABLED"

  dynamic "additional_configuration" {
    for_each = each.key == "RUNTIME_MONITORING" ? var.runtime_agent_management : {}
    content {
      name   = additional_configuration.key
      status = additional_configuration.value == "NONE" ? "DISABLED" : "ENABLED"
    }
  }
}

# The management account is not enrolled by auto-enable: the delegated
# administrator adds it as a member like any other account. No invitation:
# organisation members join without one.
resource "aws_guardduty_member" "management" {
  detector_id                = aws_guardduty_detector.this.id
  account_id                 = var.accounts.management
  email                      = data.aws_organizations_organization.this.master_account_email
  invite                     = false
  disable_email_notification = true

  depends_on = [aws_guardduty_organization_configuration.this]
}
