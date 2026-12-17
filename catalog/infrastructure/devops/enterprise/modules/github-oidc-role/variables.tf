variable "description" {
  description = "What the role is for; shown in the IAM console."
  type        = string
}

variable "managed_policy_arns" {
  description = "Managed policies to attach (AWS-managed or customer-managed)."
  type        = list(string)
  default     = []
}

variable "name" {
  description = "Role name."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub OIDC provider (bootstrap output, AWS_OIDC_PROVIDER_ARN). Passed in rather than looked up: bootstrap creates the provider in the same apply, and the apply roles have no IAM read outside /platform/."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn is the ARN of the token.actions.githubusercontent.com provider."
  }
}

variable "path" {
  description = "IAM path. Roles created by the platform live under /platform/, which is what the apply roles may manage."
  type        = string
  default     = "/platform/"
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the role, or null. Roles created by the apply roles must carry the platform boundary (bootstrap enforces it)."
  type        = string
  default     = null
}

variable "policy_json" {
  description = "Inline policy document (JSON), or null."
  type        = string
  default     = null
}

variable "repository" {
  description = "The GitHub repository whose workflows may assume the role. IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "subject_contexts" {
  description = "Contexts after the repository in `sub`, e.g. \"ref:refs/heads/main\", \"environment:production\", \"pull_request\"."
  type        = list(string)

  validation {
    condition     = length(var.subject_contexts) > 0 && alltrue([for c in var.subject_contexts : !strcontains(c, "*")])
    error_message = "List at least one exact context; wildcards are not allowed."
  }
}

variable "subject_format" {
  description = "\"immutable\" (new repositories, or opted in) or \"legacy\" (names only). Must match what the repository's tokens carry."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}
