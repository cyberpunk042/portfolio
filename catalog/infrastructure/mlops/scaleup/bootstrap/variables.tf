variable "infra_repository" {
  description = "This repository (the infrastructure code); its workflows impersonate the Terraform identities. IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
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

variable "ml_repository" {
  description = "The ML repository (the MLOps · Scale-up pipeline); its workflows impersonate the reader, trainer, builder and deploy identities. Must belong to the same owner as infra_repository: one owner ID is trusted."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.ml_repository.owner_id > 0 && var.ml_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }

  validation {
    condition     = var.ml_repository.owner_id == var.infra_repository.owner_id
    error_message = "Both repositories must belong to the same owner: the provider trusts one owner ID."
  }
}

variable "projects" {
  description = "Project IDs. shared: state, pool, CI identities, registry, DVC remote, MLflow. staging and production: one model service each. Three projects make the environments separate in IAM, quota and billing; the stack also works with one project for all three, without that separation."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "production_reviewers" {
  description = "Who approves production changes, infrastructure (infra-production) and models (production, in global/ and envs/): GitHub team and user IDs. At least one."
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
  description = "Region of the state bucket and of every regional resource."
  type        = string
  default     = "northamerica-northeast1"
}

variable "runtime_account_prefix" {
  description = "Prefix of the service account each environment's model service runs as (CLOUD_RUN_RUNTIME_SA): <prefix>-<environment>, in that environment's project."
  type        = string
  default     = "churn"

  validation {
    # Account IDs are 6-30 characters; "-production-run" adds 15.
    condition     = can(regex("^[a-z][a-z0-9-]{0,14}$", var.runtime_account_prefix))
    error_message = "Use 1-15 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "state_bucket" {
  description = "Name of the Terraform state bucket created in README §6.1 (globally unique), in the shared project."
  type        = string
}

variable "subject_format" {
  description = "Format of both repositories' OIDC `sub` claim: \"immutable\" (repositories created after 2026-07-15, or opted in) or \"legacy\". The apply and deploy identities trust exact subjects, so this must match what the tokens carry."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}
