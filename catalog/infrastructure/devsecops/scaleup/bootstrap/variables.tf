variable "account_id" {
  description = "The AWS account the security baseline is applied to (12 digits)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}

variable "region" {
  description = "AWS region of the state bucket and of the baseline's regional services."
  type        = string
}

variable "state_bucket" {
  description = "Name of the S3 bucket created by hand for Terraform state (README §6.1)."
  type        = string
}

variable "security_repository" {
  description = "This repository (the security infrastructure). Its workflows assume the Terraform roles. IDs: gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'"
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.security_repository.owner_id > 0 && var.security_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }
}

variable "app_repository" {
  description = "The application repository (the DevSecOps · Scale-up pipeline), whose security settings ../github manages. Bootstrap only publishes it to this repository's workflows (APP_REPOSITORY)."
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

variable "subject_format" {
  description = "GitHub OIDC subject format of this repository: \"immutable\" (repo:OWNER@ID/REPO@ID:…, repositories created after 2026-07-15 or opted in) or \"legacy\" (repo:OWNER/REPO:…)."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}

variable "security_reviewers" {
  description = "Who approves every apply (environments infra-account and infra-github): GitHub team and user IDs. At least one."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.security_reviewers.teams) + length(var.security_reviewers.users) > 0
    error_message = "The infra-* environments need at least one reviewer."
  }
}

variable "github_apps" {
  description = "Client IDs of the two GitHub Apps installed on the application repository (README §6.2): `plan` read-only, `apply` read and write. Identifiers, not secrets; the private keys are set by hand as Actions secrets and never pass through Terraform."
  type = object({
    plan_client_id  = string
    apply_client_id = string
  })

  validation {
    condition     = var.github_apps.plan_client_id != var.github_apps.apply_client_id
    error_message = "The plan and apply Apps must be two different Apps."
  }
}
