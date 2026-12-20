variable "github_organization" {
  description = "The GitHub organisation (the security repository's owner; TF_VAR_github_organization in .github/workflows/_root.yml)."
  type        = string
}

variable "required_workflow" {
  description = "The organisation's security workflow, required on the default branch of every repository: the central repository's ID, the workflow's path in it, and the ref it runs from (a protected branch or tag of that repository)."
  type = object({
    repository_id = number
    path          = string
    ref           = optional(string, "refs/heads/main")
  })

  validation {
    condition     = var.required_workflow.repository_id > 0 && can(regex("^\\.github/workflows/[^/]+\\.ya?ml$", var.required_workflow.path))
    error_message = "Give the numeric repository ID and a path under .github/workflows/."
  }
}

variable "excluded_repositories" {
  description = "Repositories the security baseline ruleset leaves out, by name. Each exclusion is a reviewed exception; this repository is governed by its own ruleset (bootstrap)."
  type        = list(string)
  default     = []
}

variable "allowed_action_patterns" {
  description = "Actions from outside GitHub (actions/*, github/*) that workflows may use, as owner/repo@* patterns. Everything else is refused, and every action must be pinned to a full commit SHA."
  type        = list(string)
  # Every outside action the DevSecOps · Enterprise pipeline and this stack's
  # workflow use (a test in the portfolio keeps this list complete), plus
  # setup-trivy, which trivy-action calls itself.
  default = [
    "anchore/sbom-action@*",
    "anchore/scan-action@*",
    "aquasecurity/setup-trivy@*",
    "aquasecurity/trivy-action@*",
    "aws-actions/configure-aws-credentials@*",
    "docker/build-push-action@*",
    "docker/login-action@*",
    "docker/metadata-action@*",
    "docker/setup-buildx-action@*",
    "hashicorp/setup-terraform@*",
    "sigstore/cosign-installer@*",
    "terraform-linters/setup-tflint@*",
  ]

  validation {
    condition     = alltrue([for p in var.allowed_action_patterns : can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_./*-]+@", p))])
    error_message = "Each pattern is owner/repo[/path]@ref, e.g. aquasecurity/trivy-action@*."
  }
}

variable "code_scanning" {
  description = "Code scanning results required on every default branch: the tool, and the alert levels that block a merge. security_alerts_threshold: none, critical, high_or_higher, medium_or_higher, all. alerts_threshold (non-security alerts): none, errors, errors_and_warnings, all."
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
