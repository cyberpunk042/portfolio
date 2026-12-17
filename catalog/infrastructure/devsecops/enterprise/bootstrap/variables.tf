variable "accounts" {
  description = "The three accounts this stack configures: the organisation's management account, the security tooling account (delegated administrator of every security service and of policy management) and the log-archive account."
  type = object({
    management  = string
    security    = string
    log_archive = string
  })

  validation {
    condition     = alltrue([for id in values(var.accounts) : can(regex("^[0-9]{12}$", id))]) && length(distinct(values(var.accounts))) == 3
    error_message = "Give three different 12-digit account IDs: the security tooling must not live in the management or log-archive account."
  }
}

variable "admin_role_name" {
  description = "Role in each member account that the management account's administrators can assume (created by AWS Organizations with the account)."
  type        = string
  default     = "OrganizationAccountAccessRole"
}

variable "region" {
  description = "Home region: state, the organisation trail's home, Security Hub's aggregation region."
  type        = string
}

variable "state_bucket" {
  description = "Name of the S3 bucket created by hand in the security account for Terraform state (README §6.1)."
  type        = string
}

variable "security_repository" {
  description = "This repository. Its workflows assume the Terraform roles. IDs: gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'"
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

variable "subject_format" {
  description = "GitHub OIDC subject format of this repository: \"immutable\" (repositories created after 2026-07-15 or opted in) or \"legacy\"."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}

variable "security_reviewers" {
  description = "Who approves every apply (the infra-* environments): GitHub team and user IDs. At least one."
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
  description = "Client IDs of the two GitHub Apps installed on the organisation (README §6.2): `plan` read-only, `apply` read and write. Identifiers, not secrets; the private keys are Actions secrets set by hand."
  type = object({
    plan_client_id  = string
    apply_client_id = string
  })

  validation {
    condition     = var.github_apps.plan_client_id != var.github_apps.apply_client_id
    error_message = "The plan and apply Apps must be two different Apps."
  }
}

variable "extra_service_access_principals" {
  description = "Services your organisation already trusts besides the security services this stack needs (for example sso.amazonaws.com). Bootstrap adopts the organisation; anything trusted today and missing here would be removed."
  type        = set(string)
  default     = []
}

variable "log_archive_ready" {
  description = "Turn on in the second bootstrap apply, once ../log-archive has created the buckets and the key (README §6.5): the organisation trail and the management account's Config recorder deliver there."
  type        = bool
  default     = false
}

variable "organization_id" {
  description = "The AWS organisation (o-…), adopted by bootstrap: aws organizations describe-organization --query Organization.Id"
  type        = string

  validation {
    condition     = can(regex("^o-[a-z0-9]{10,32}$", var.organization_id))
    error_message = "organization_id looks like o-abcd123456."
  }
}
