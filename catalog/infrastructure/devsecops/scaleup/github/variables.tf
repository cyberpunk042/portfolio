variable "app_repository" {
  description = "The application repository (repository variable APP_REPOSITORY, set by bootstrap)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "required_checks" {
  description = "Status checks every pull request to main must pass, reported by GitHub Actions: `security-gate` of the DevSecOps · Scale-up pipeline (devsecops.yml)."
  type        = set(string)
  default     = ["security-gate"]

  validation {
    condition     = contains(var.required_checks, "security-gate")
    error_message = "security-gate is the pipeline's aggregate result; it cannot be dropped from the required checks."
  }
}

variable "code_scanning" {
  description = "Code scanning results required on main: the tool, and the alert levels that block a merge. security_alerts_threshold: none, critical, high_or_higher, medium_or_higher, all. alerts_threshold (non-security alerts): none, errors, errors_and_warnings, all."
  type = object({
    tool                      = optional(string, "CodeQL")
    security_alerts_threshold = optional(string, "high_or_higher")
    alerts_threshold          = optional(string, "errors")
  })
  default = {}

  validation {
    condition     = contains(["critical", "high_or_higher", "medium_or_higher", "all"], var.code_scanning.security_alerts_threshold)
    error_message = "security_alerts_threshold must block at least critical alerts: critical, high_or_higher, medium_or_higher or all."
  }

  validation {
    condition     = contains(["none", "errors", "errors_and_warnings", "all"], var.code_scanning.alerts_threshold)
    error_message = "alerts_threshold must be none, errors, errors_and_warnings or all."
  }
}
