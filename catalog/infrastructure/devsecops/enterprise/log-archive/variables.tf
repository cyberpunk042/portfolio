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
  description = "The AWS organisation (repository variable ORGANIZATION_ID). The organisation trail writes under AWSLogs/<organization_id>/; only its accounts' Config recorders may write history."
  type        = string

  validation {
    condition     = can(regex("^o-[a-z0-9]{10,32}$", var.organization_id))
    error_message = "organization_id looks like o-abcd123456."
  }
}

variable "region" {
  description = "Home region: the buckets, the key, and the organisation trail's home."
  type        = string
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
  description = "Object Lock of the CloudTrail archive. COMPLIANCE: nobody, not even the log-archive account's root user, can delete a log or shorten its lock until it expires. GOVERNANCE: an administrator with s3:BypassGovernanceRetention still can; use it only while trying the stack out (README §8)."
  type = object({
    mode = string
    days = number
  })
  default = {
    mode = "COMPLIANCE"
    days = 365
  }

  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.log_lock.mode) && var.log_lock.days >= 1
    error_message = "log_lock.mode is GOVERNANCE or COMPLIANCE, log_lock.days at least 1."
  }

  validation {
    condition     = var.log_lock.days <= var.log_retention_days
    error_message = "Logs cannot expire before their lock does: log_lock.days must not exceed log_retention_days."
  }
}
