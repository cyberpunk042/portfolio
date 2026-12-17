variable "accounts" {
  description = "The organisation's management, security and log-archive accounts (repository variable ACCOUNTS)."
  type = object({
    management  = string
    security    = string
    log_archive = string
  })

  validation {
    condition     = alltrue([for id in values(var.accounts) : can(regex("^[0-9]{12}$", id))]) && length(distinct(values(var.accounts))) == 3
    error_message = "Give three different 12-digit account IDs."
  }
}

variable "organization_id" {
  description = "The AWS organisation (repository variable ORGANIZATION_ID): the data perimeter's boundary."
  type        = string

  validation {
    condition     = can(regex("^o-[a-z0-9]{10,32}$", var.organization_id))
    error_message = "organization_id looks like o-abcd123456."
  }
}

variable "region" {
  description = "The one region the organisation works in: every other region is denied, except for global services."
  type        = string
}

variable "admin_role_name" {
  description = "The role administrators reach member accounts through from the management account (bootstrap's admin_role_name). The break-glass path: exempt from the baseline protection, nothing else."
  type        = string
  default     = "OrganizationAccountAccessRole"
}

variable "global_service_actions" {
  description = "Actions exempt from the region restriction because their service is global (its endpoint is in us-east-1). Adapted from AWS's \"Deny access to AWS based on the requested AWS Region\" example; compare with its current version before relying on it (README §10)."
  type        = list(string)
  default = [
    "account:*", "acm:*", "aws-marketplace:*", "aws-marketplace-management:*", "aws-portal:*",
    "budgets:*", "ce:*", "cloudfront:*", "cur:*", "directconnect:*",
    "ec2:DescribeRegions", "ec2:DescribeTransitGateways", "ec2:DescribeVpnGateways",
    "fms:*", "globalaccelerator:*", "health:*", "iam:*", "networkmanager:*",
    "organizations:*", "pricing:*", "route53:*", "route53domains:*",
    "s3:GetAccountPublic*", "s3:ListAllMyBuckets", "s3:ListMultiRegionAccessPoints", "s3:PutAccountPublic*",
    "shield:*", "sts:*", "support:*", "trustedadvisor:*", "waf:*", "waf-regional:*", "wafv2:*",
  ]

  validation {
    condition     = alltrue([for a in var.global_service_actions : can(regex("^[a-z0-9-]+:[A-Za-z*]+$", a))])
    error_message = "Each entry is an IAM action or service:* pattern."
  }
}

variable "trusted_external_accounts" {
  description = "Accounts outside the organisation that may still reach its data (a partner, a vendor's scanner). Empty by default: the perimeter is the organisation."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for id in var.trusted_external_accounts : can(regex("^[0-9]{12}$", id))])
    error_message = "trusted_external_accounts are 12-digit account IDs."
  }
}

variable "policy_targets" {
  description = "Where the guardrails are attached: OU or root IDs. Empty (the default) means the organisation root, every account. Name a test OU first to roll them out gradually (README §6.6)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for t in var.policy_targets : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", t))])
    error_message = "policy_targets are root (r-…) or OU (ou-…-…) IDs."
  }
}
