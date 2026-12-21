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

variable "region" {
  description = "Home region: every regional service is configured here, and the region-restriction SCP (../organization) denies the others."
  type        = string
}

variable "log_key_id" {
  description = "ID of ../log-archive's key (its output log_key_arn, the part after key/). The Config recorders encrypt what they deliver with it."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.log_key_id)) || can(regex("^mrk-[0-9a-f]{32}$", var.log_key_id))
    error_message = "log_key_id is a KMS key ID: 1234abcd-12ab-34cd-56ef-1234567890ab."
  }
}

variable "alert_emails" {
  description = "Addresses that receive high-severity findings and root credential use from every account. Each must confirm its SNS subscription once."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0 && alltrue([for e in var.alert_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "alert_emails needs at least one valid address: findings nobody reads protect nothing."
  }
}

variable "securityhub_standards" {
  description = "Security Hub CSPM standards every account is subscribed to, as `<name>/v/<version>` (the standards ARN without its prefix)."
  type        = set(string)
  default = [
    "aws-foundational-security-best-practices/v/1.0.0",
    "cis-aws-foundations-benchmark/v/3.0.0",
  ]

  validation {
    condition     = length(var.securityhub_standards) > 0 && alltrue([for s in var.securityhub_standards : can(regex("^[a-z0-9-]+/v/[0-9.]+$", s))])
    error_message = "Give at least one standard, as <name>/v/<version>."
  }
}

variable "alert_severities" {
  description = "Security Hub severity labels e-mailed, from every account. Root credential use is e-mailed whatever its severity."
  type        = set(string)
  default     = ["HIGH", "CRITICAL"]

  validation {
    condition     = length(var.alert_severities) > 0 && alltrue([for s in var.alert_severities : contains(["INFORMATIONAL", "LOW", "MEDIUM", "HIGH", "CRITICAL"], s)])
    error_message = "alert_severities: one or more of INFORMATIONAL, LOW, MEDIUM, HIGH, CRITICAL."
  }
}

variable "guardduty_features" {
  description = "GuardDuty protection plans for every account: ALL (existing and new accounts), NEW or NONE. Each is billed by usage."
  type        = map(string)
  default = {
    S3_DATA_EVENTS         = "ALL"
    EBS_MALWARE_PROTECTION = "ALL"
    RDS_LOGIN_EVENTS       = "ALL"
    LAMBDA_NETWORK_LOGS    = "ALL"
    EKS_AUDIT_LOGS         = "ALL"
    RUNTIME_MONITORING     = "ALL"
    # Bedrock and SageMaker model invocations, read from the trail; billed
    # by usage like the plans above. AI_ANALYST (AI-written investigations,
    # a preview) cannot be set organisation-wide: it stays at its default,
    # off, in every account.
    AI_PROTECTION = "ALL"
  }

  validation {
    condition     = alltrue([for s in values(var.guardduty_features) : contains(["ALL", "NEW", "NONE"], s)])
    error_message = "Each GuardDuty feature must be ALL, NEW or NONE."
  }

  validation {
    condition     = !contains(keys(var.guardduty_features), "EKS_RUNTIME_MONITORING")
    error_message = "Use RUNTIME_MONITORING (EKS, ECS and EC2); EKS_RUNTIME_MONITORING is its EKS-only predecessor and cannot be combined with it."
  }
}

variable "runtime_agent_management" {
  description = "Which runtime agents GuardDuty installs and updates itself in every account when RUNTIME_MONITORING is on: ALL, NEW or NONE per platform."
  type        = map(string)
  default = {
    EKS_ADDON_MANAGEMENT         = "ALL"
    ECS_FARGATE_AGENT_MANAGEMENT = "ALL"
    EC2_AGENT_MANAGEMENT         = "ALL"
  }

  validation {
    condition     = alltrue([for s in values(var.runtime_agent_management) : contains(["ALL", "NEW", "NONE"], s)])
    error_message = "Each agent setting must be ALL, NEW or NONE."
  }
}

variable "inspector_resource_types" {
  description = "What Amazon Inspector scans continuously in every account: EC2 instances, ECR images, Lambda functions (packages), Lambda code."
  type        = set(string)
  default     = ["EC2", "ECR", "LAMBDA"]

  validation {
    condition     = length(var.inspector_resource_types) > 0 && alltrue([for t in var.inspector_resource_types : contains(["EC2", "ECR", "LAMBDA", "LAMBDA_CODE"], t)])
    error_message = "inspector_resource_types: one or more of EC2, ECR, LAMBDA, LAMBDA_CODE."
  }

  validation {
    condition     = !contains(var.inspector_resource_types, "LAMBDA_CODE") || contains(var.inspector_resource_types, "LAMBDA")
    error_message = "Lambda code scanning requires Lambda standard scanning (LAMBDA)."
  }
}

variable "unused_access_days" {
  description = "Roles, users, keys and permissions unused for this many days, in any account, become Access Analyzer findings. null turns the (paid) unused-access analyzer off."
  type        = number
  default     = 90
  nullable    = true

  validation {
    condition     = var.unused_access_days == null || (var.unused_access_days >= 1 && var.unused_access_days <= 365)
    error_message = "unused_access_days must be between 1 and 365, or null."
  }
}
