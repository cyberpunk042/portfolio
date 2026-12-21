variable "account_id" {
  description = "The AWS account to baseline (repository variable AWS_ACCOUNT_ID)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}

variable "region" {
  description = "Region of the regional services (Security Hub, Config, GuardDuty, Inspector, Access Analyzer, account defaults). The trail covers every region."
  type        = string
}

variable "alert_emails" {
  description = "Addresses that receive high-severity findings, root credential use and budget alerts. Each must confirm its SNS subscription once."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0 && alltrue([for e in var.alert_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "alert_emails needs at least one valid address: findings nobody reads protect nothing."
  }
}

variable "security_contact" {
  description = "The account's security alternate contact: who AWS writes to about abuse reports and compromised credentials."
  type = object({
    name  = string
    title = string
    email = string
    phone = string
  })
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD. An unexpected bill is often the first sign of stolen credentials (crypto-mining)."
  type        = number

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be positive."
  }
}

variable "log_retention_days" {
  description = "Days CloudTrail logs and Config history are kept before they expire."
  type        = number
  default     = 400

  validation {
    condition     = var.log_retention_days >= 365
    error_message = "Keep at least a year of logs: intrusions are often found months later, and audits look back a year."
  }
}

variable "log_lock" {
  description = "Object Lock of the CloudTrail archive. GOVERNANCE: no Terraform role can shorten or bypass it (bootstrap denies s3:BypassGovernanceRetention), an account administrator still can. COMPLIANCE: nobody can, not even the root user, until each log's lock expires. Start with GOVERNANCE; switch once the retention is settled (README §8)."
  type = object({
    mode = string
    days = number
  })
  default = {
    mode = "GOVERNANCE"
    days = 365
  }

  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.log_lock.mode)
    error_message = "log_lock.mode must be GOVERNANCE or COMPLIANCE."
  }

  validation {
    condition     = var.log_lock.days >= 365 && var.log_lock.days <= var.log_retention_days
    error_message = "log_lock.days must be at least 365 and no longer than log_retention_days: a log must stay locked for a year and expire after its lock."
  }
}

variable "securityhub_standards" {
  description = "Security Hub CSPM standards to subscribe, as `<name>/v/<version>` (the standards ARN without its prefix)."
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
  description = "Security Hub severity labels e-mailed. Every finding source (GuardDuty, Inspector, Access Analyzer, Config controls) arrives through Security Hub. Root credential use is e-mailed whatever its severity."
  type        = set(string)
  default     = ["HIGH", "CRITICAL"]

  validation {
    condition     = length(var.alert_severities) > 0 && alltrue([for s in var.alert_severities : contains(["INFORMATIONAL", "LOW", "MEDIUM", "HIGH", "CRITICAL"], s)])
    error_message = "alert_severities: one or more of INFORMATIONAL, LOW, MEDIUM, HIGH, CRITICAL."
  }
}

variable "guardduty_features" {
  description = "GuardDuty protection plans, ENABLED or DISABLED. Each is billed by usage, so a plan for a service you do not run costs nothing."
  type        = map(string)
  default = {
    S3_DATA_EVENTS         = "ENABLED"
    EBS_MALWARE_PROTECTION = "ENABLED"
    RDS_LOGIN_EVENTS       = "ENABLED"
    LAMBDA_NETWORK_LOGS    = "ENABLED"
    EKS_AUDIT_LOGS         = "ENABLED"
    RUNTIME_MONITORING     = "ENABLED"
    # Bedrock and SageMaker model invocations, read from the trail; billed
    # by usage like the plans above.
    AI_PROTECTION = "ENABLED"
    # AI-written investigations of findings; a preview at the time of
    # writing, so off until it is generally available.
    AI_ANALYST = "DISABLED"
  }

  validation {
    condition     = alltrue([for s in values(var.guardduty_features) : contains(["ENABLED", "DISABLED"], s)])
    error_message = "Each GuardDuty feature must be ENABLED or DISABLED."
  }

  validation {
    condition     = !contains(keys(var.guardduty_features), "EKS_RUNTIME_MONITORING")
    error_message = "Use RUNTIME_MONITORING (EKS, ECS and EC2); EKS_RUNTIME_MONITORING is its EKS-only predecessor and cannot be combined with it."
  }
}

variable "runtime_agent_management" {
  description = "Which runtime agents GuardDuty installs and updates itself when RUNTIME_MONITORING is enabled: ENABLED or DISABLED per platform."
  type        = map(string)
  default = {
    EKS_ADDON_MANAGEMENT         = "ENABLED"
    ECS_FARGATE_AGENT_MANAGEMENT = "ENABLED"
    EC2_AGENT_MANAGEMENT         = "ENABLED"
  }

  validation {
    condition     = alltrue([for s in values(var.runtime_agent_management) : contains(["ENABLED", "DISABLED"], s)])
    error_message = "Each agent setting must be ENABLED or DISABLED."
  }
}

variable "inspector_resource_types" {
  description = "What Amazon Inspector scans continuously: EC2 instances, ECR images, Lambda functions (packages), Lambda code."
  type        = set(string)
  default     = ["EC2", "ECR", "LAMBDA"]

  validation {
    condition     = length(var.inspector_resource_types) > 0 && alltrue([for t in var.inspector_resource_types : contains(["EC2", "ECR", "LAMBDA", "LAMBDA_CODE"], t)])
    error_message = "inspector_resource_types: one or more of EC2, ECR, LAMBDA, LAMBDA_CODE."
  }
}

variable "unused_access_days" {
  description = "Roles, users, keys and permissions unused for this many days become Access Analyzer findings. null turns the (paid) unused-access analyzer off."
  type        = number
  default     = 90
  nullable    = true

  validation {
    condition     = var.unused_access_days == null || (var.unused_access_days >= 1 && var.unused_access_days <= 365)
    error_message = "unused_access_days must be between 1 and 365, or null."
  }
}
