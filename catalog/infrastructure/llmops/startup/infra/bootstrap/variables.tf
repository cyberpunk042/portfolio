variable "subscription_id" {
  description = "Azure subscription that hosts the assistant."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID."
  }
}

variable "tenant_id" {
  description = "Entra ID tenant of the subscription."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.tenant_id))
    error_message = "tenant_id must be a tenant GUID."
  }
}

variable "location" {
  description = "Azure region of every resource. It must offer the two models and the safety evaluators (README §6)."
  type        = string
  default     = "swedencentral"
}

variable "name" {
  description = "Short name used in every resource name (lowercase letters and digits)."
  type        = string
  default     = "assistant"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "name must be 3-12 lowercase letters and digits, starting with a letter."
  }
}

variable "state_storage_account" {
  description = "Name of the state storage account created in README §6.1 (globally unique, 3-24 lowercase letters and digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.state_storage_account))
    error_message = "state_storage_account must be 3-24 lowercase letters and digits."
  }
}

variable "github_repository" {
  description = <<-EOT
    The GitHub repository allowed to run Terraform, evaluate and deploy. Entra
    ID compares a token's subject with each federated credential EXACTLY, so
    the names and the numeric IDs must be right. Read them with:
      gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'
  EOT
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.github_repository.owner_id > 0 && var.github_repository.id > 0
    error_message = "owner_id and id must be the numeric GitHub IDs, not names."
  }
}

variable "oidc_subject_format" {
  description = <<-EOT
    The format of the `sub` claim in this repository's GitHub OIDC tokens:
      immutable  repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>  (new repositories,
                 or repositories that opted in; immune to a renamed or
                 re-registered name)
      legacy     repo:OWNER/REPO:<context>
    It must match what the tokens actually carry, or every sign-in fails.
  EOT
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.oidc_subject_format)
    error_message = "oidc_subject_format must be \"immutable\" or \"legacy\"."
  }
}

variable "grantable_role_ids" {
  description = <<-EOT
    The only built-in roles tf-apply may assign or remove in the application's
    resource group, by role definition GUID. Must cover every
    azurerm_role_assignment in the application stack (infra/iam.tf).
  EOT
  type        = map(string)
  default = {
    "Cognitive Services OpenAI User" = "5e0bd9bd-7b93-4f28-af87-19fc36ad61bd"
    "Foundry User"                   = "53ca6127-db72-4b80-b1b0-d745d6d5456d"
    "AcrPull"                        = "7f951dda-4ed3-4680-a7ca-43fe172d538d"
    "AcrPush"                        = "8311e382-0749-4cb8-b61a-304f252e45ec"
    "Container Apps Contributor"     = "358470bc-b998-42bd-ab17-a7e34c199c0f"
    "Reader"                         = "acdd72a7-3385-48ef-bd42-f606fba81ae7"
  }

  validation {
    condition     = alltrue([for id in values(var.grantable_role_ids) : can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id))])
    error_message = "Every role id must be a role definition GUID."
  }

  # Owner, User Access Administrator and RBAC Administrator would let
  # tf-apply give itself (or anyone) unlimited rights.
  validation {
    condition = length(setintersection(values(var.grantable_role_ids), [
      "8e3af657-a8ff-443c-a75c-2fe8c4bcb635", # Owner
      "18d7d88d-d35e-4fb5-a5c3-7773c20a72d9", # User Access Administrator
      "f58310d9-a9f6-439a-9e8d-f62e7b41a168", # Role Based Access Control Administrator
      "b24988ac-6180-42a0-ab88-20f7382dd24c", # Contributor
    ])) == 0
    error_message = "tf-apply may not grant Owner, User Access Administrator, RBAC Administrator or Contributor."
  }
}

variable "tags" {
  description = "Tags added to every resource that supports them."
  type        = map(string)
  default     = {}
}

variable "state_log_retention_days" {
  description = "How long the Terraform state's access logs are kept, in days."
  type        = number
  default     = 90

  validation {
    condition     = var.state_log_retention_days >= 30 && var.state_log_retention_days <= 730
    error_message = "Between 30 and 730 days."
  }
}
