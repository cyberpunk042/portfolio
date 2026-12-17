variable "infra_repository" {
  description = "This repository (the infrastructure code). Its workflows assume the Terraform roles. IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.infra_repository.owner_id > 0 && var.infra_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }
}

variable "production_reviewers" {
  description = "Who approves production infrastructure changes (the infra-production environment): GitHub team and user IDs. At least one."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.production_reviewers.teams) + length(var.production_reviewers.users) > 0
    error_message = "infra-production needs at least one reviewer."
  }
}

variable "region" {
  description = "AWS region of the state bucket and of every regional resource."
  type        = string
  default     = "ca-central-1"
}

variable "state_bucket" {
  description = "Name of the state bucket created by hand before the first apply (README §6.1)."
  type        = string
}

variable "subject_format" {
  description = "Format of the OIDC `sub` claim of both repositories: \"immutable\" (created after 2026-07-15, or opted in) or \"legacy\"."
  type        = string
  default     = "immutable"
}
