variable "accounts" {
  description = "AWS account IDs. shared: shared services (ECR, the hub roles GitHub reaches, the bootstrap state). staging and production: one EKS platform each."
  type = object({
    shared     = string
    staging    = string
    production = string
  })

  validation {
    condition     = alltrue([for id in values(var.accounts) : can(regex("^[0-9]{12}$", id))]) && length(toset(values(var.accounts))) == 3
    error_message = "Three different 12-digit account IDs."
  }
}

variable "admin_role_name" {
  description = "Role the administrator assumes in each account to apply bootstrap. OrganizationAccountAccessRole is the one AWS Organizations creates in member accounts."
  type        = string
  default     = "OrganizationAccountAccessRole"
}

variable "app_repository" {
  description = "The application monorepo (the DevOps · Enterprise pipeline). Bootstrap only publishes its identity to this repository's workflows; its settings are managed by shared/github. IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.app_repository.owner_id > 0 && var.app_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }
}

variable "change_approvers" {
  description = "Who approves production changes, infrastructure (infra-production) and deployments (production): GitHub team and user IDs. At least one."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.change_approvers.teams) + length(var.change_approvers.users) > 0
    error_message = "infra-production needs at least one approver."
  }
}

variable "gitops_repository" {
  description = "The GitOps repository Argo CD reads (apps/<service>/overlays/<env>). IDs as for app_repository."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.gitops_repository.owner_id > 0 && var.gitops_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }
}

variable "infra_repository" {
  description = "This repository (the infrastructure code). Its workflows reach the hub roles. IDs as for app_repository."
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

variable "region" {
  description = "AWS region of the state buckets and of every regional resource."
  type        = string
  default     = "ca-central-1"
}

variable "state_buckets" {
  description = "Name of each account's state bucket, created by hand before the first apply (README §6.1)."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "subject_format" {
  description = "Format of the OIDC `sub` claim of the repositories: \"immutable\" (created after 2026-07-15, or opted in) or \"legacy\"."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}
