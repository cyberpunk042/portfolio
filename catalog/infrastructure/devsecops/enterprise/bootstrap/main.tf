# The organisation itself, adopted: which services it trusts, which policy
# types it enforces. Then every security service is handed to the security
# account, so nothing routine ever needs the management account again.

import {
  to = aws_organizations_organization.this
  id = var.organization_id
}

locals {
  # Trusted access for the services this stack delegates.
  security_service_principals = [
    "access-analyzer.amazonaws.com",
    "cloudtrail.amazonaws.com",
    "config-multiaccountsetup.amazonaws.com",
    "config.amazonaws.com",
    "guardduty.amazonaws.com",
    "iam.amazonaws.com",
    "inspector2.amazonaws.com",
    "malware-protection.guardduty.amazonaws.com",
    "member.org.stacksets.cloudformation.amazonaws.com",
    "securityhub.amazonaws.com",
  ]

  # Delegated administrators registered through AWS Organizations directly;
  # GuardDuty, Security Hub and Inspector have their own resources below.
  # CloudTrail is not delegated: the organisation trail stays with the
  # management account (trail.tf).
  organizations_delegations = toset([
    "access-analyzer.amazonaws.com",
    "config.amazonaws.com",
    "member.org.stacksets.cloudformation.amazonaws.com",
  ])
}

resource "aws_organizations_organization" "this" {
  feature_set                   = "ALL"
  aws_service_access_principals = sort(setunion(local.security_service_principals, var.extra_service_access_principals))
  enabled_policy_types          = ["DECLARATIVE_POLICY_EC2", "RESOURCE_CONTROL_POLICY", "SERVICE_CONTROL_POLICY"]

  lifecycle {
    prevent_destroy = true
  }
}

# Member accounts have no root password or access keys; root tasks
# (unlocking a bucket policy, for instance) are short sessions started from
# the management account.
resource "aws_iam_organizations_features" "this" {
  enabled_features = ["RootCredentialsManagement", "RootSessions"]

  depends_on = [aws_organizations_organization.this]
}

resource "aws_guardduty_organization_admin_account" "security" {
  admin_account_id = var.accounts.security

  depends_on = [aws_organizations_organization.this]
}

resource "aws_securityhub_organization_admin_account" "security" {
  admin_account_id = var.accounts.security

  depends_on = [aws_organizations_organization.this]
}

resource "aws_inspector2_delegated_admin_account" "security" {
  account_id = var.accounts.security

  depends_on = [aws_organizations_organization.this]
}

resource "aws_organizations_delegated_administrator" "security" {
  for_each = local.organizations_delegations

  account_id        = var.accounts.security
  service_principal = each.key

  depends_on = [aws_organizations_organization.this]
}

locals {
  # Kept as a local so the tests can assert the document AWS receives.
  # The pattern follows AWS's resource-based delegation examples (AWS
  # Organizations User Guide, "Resource-based policy examples").
  delegation_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "SecurityAccountReadsTheOrganization"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action = [
          "organizations:DescribeOrganization", "organizations:DescribeOrganizationalUnit",
          "organizations:DescribeAccount", "organizations:DescribePolicy",
          "organizations:DescribeEffectivePolicy", "organizations:ListRoots",
          "organizations:ListOrganizationalUnitsForParent", "organizations:ListParents",
          "organizations:ListChildren", "organizations:ListAccounts",
          "organizations:ListAccountsForParent", "organizations:ListPolicies",
          "organizations:ListPoliciesForTarget", "organizations:ListTargetsForPolicy",
          "organizations:ListTagsForResource",
        ]
        Resource = "*"
      },
      {
        # Only these three policy types: the security account cannot touch
        # backup, tag or AI opt-out policies, nor the organisation's shape.
        Sid       = "SecurityAccountManagesGuardrailPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action = [
          "organizations:CreatePolicy", "organizations:UpdatePolicy", "organizations:DeletePolicy",
          "organizations:AttachPolicy", "organizations:DetachPolicy",
          "organizations:TagResource", "organizations:UntagResource",
        ]
        Resource = "*"
        Condition = {
          StringLikeIfExists = {
            "organizations:PolicyType" = ["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY", "DECLARATIVE_POLICY_EC2"]
          }
        }
      },
    ]
  })
}

resource "aws_organizations_resource_policy" "delegation" {
  content = local.delegation_policy

  depends_on = [aws_organizations_organization.this]
}
