variable "subscription_ids" {
  description = <<-EOT
    The three subscriptions of the stack:
      shared      the Terraform state, the identities, the registry
      staging     everything staging runs on, and its network
      production  everything production runs on, and its network
    A subscription is Azure's strongest boundary short of a tenant: its own
    quotas, budgets, policies and role assignments.
  EOT
  type = object({
    shared     = string
    staging    = string
    production = string
  })

  validation {
    condition     = alltrue([for id in values(var.subscription_ids) : can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id))])
    error_message = "Each subscription ID must be a GUID."
  }

  validation {
    condition     = length(toset(values(var.subscription_ids))) == 3
    error_message = "shared, staging and production must be three different subscriptions."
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
  description = "Azure region of every resource. It must offer the three models, the safety evaluators, the semantic ranker, Content Safety's Prompt Shields, API Management Standard v2 with virtual network integration, and Azure private networking for GitHub-hosted runners (README §6)."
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

variable "unique_suffix" {
  description = <<-EOT
    Lowercase letters and digits appended to the names that must be unique
    across Azure (Foundry subdomains, search services, gateways, registry).
    The environments must be given the same value.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{4,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 4-8 lowercase letters and digits."
  }
}

variable "production_reviewers" {
  description = <<-EOT
    Who approves production: the infra-production environment (Terraform
    applies) and the production environment (releases). Numeric GitHub IDs:
      gh api users/LOGIN --jq .id          gh api orgs/ORG/teams/SLUG --jq .id
    At least one; GitHub allows up to six in total.
  EOT
  type = object({
    users = optional(list(number), [])
    teams = optional(list(number), [])
  })

  validation {
    condition     = length(var.production_reviewers.users) + length(var.production_reviewers.teams) >= 1
    error_message = "Production needs at least one reviewer."
  }

  validation {
    condition     = length(var.production_reviewers.users) + length(var.production_reviewers.teams) <= 6
    error_message = "GitHub allows at most six reviewers per environment."
  }
}

variable "model_risk_reviewers" {
  description = <<-EOT
    The model-risk function: who approves the model-risk environment, after
    reading a release's risk report (pipeline README §3.5). Numeric GitHub
    IDs, as for production_reviewers. Keep them separate from the release
    managers: one group approves behaviour, the other the release.
  EOT
  type = object({
    users = optional(list(number), [])
    teams = optional(list(number), [])
  })

  validation {
    condition     = length(var.model_risk_reviewers.users) + length(var.model_risk_reviewers.teams) >= 1
    error_message = "Model risk needs at least one reviewer."
  }

  validation {
    condition     = length(var.model_risk_reviewers.users) + length(var.model_risk_reviewers.teams) <= 6
    error_message = "GitHub allows at most six reviewers per environment."
  }
}

variable "github_business_id" {
  description = <<-EOT
    The GitHub organisation's databaseId, which GitHub's network settings
    resource is tied to (README §6.3). Read it with:
      gh api graphql -f query='{ organization(login: "ORG") { databaseId } }'
  EOT
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.github_business_id))
    error_message = "github_business_id is the numeric databaseId of the organisation."
  }
}

variable "address_spaces" {
  description = "Each environment's virtual network, a /22 that overlaps no network you will connect (modules/landing-zone)."
  type = object({
    staging    = string
    production = string
  })
  default = {
    staging    = "10.40.0.0/22"
    production = "10.41.0.0/22"
  }

  validation {
    condition     = var.address_spaces.staging != var.address_spaces.production
    error_message = "The two networks must not overlap."
  }
}

variable "judge_is_reasoning_model" {
  description = "Whether the environments' judge deployment is a reasoning model (the default, gpt-5.1): the evaluation SDK calls those differently."
  type        = bool
  default     = true
}

variable "trace_sample_rate" {
  description = <<-EOT
    Share of answers whose redacted question and answer are written as a
    trace (pipeline README §3.6). Traces are personal data: staging serves
    only the pipeline, so it writes none by default.
  EOT
  type = object({
    staging    = number
    production = number
  })
  default = { staging = 0, production = 0.02 }

  validation {
    condition     = alltrue([for r in values(var.trace_sample_rate) : r >= 0 && r <= 0.2])
    error_message = "Sample rates must be between 0 and 0.2: traces are personal data, keep few."
  }
}

variable "grantable_role_ids" {
  description = <<-EOT
    The only built-in roles an environment's tf-apply identity may assign or
    remove in that environment's resource group, by role definition GUID.
    Must cover every azurerm_role_assignment in modules/environment/iam.tf.
    Cognitive Services User: the gateway's identity on Content Safety.
  EOT
  type        = map(string)
  default = {
    "Cognitive Services OpenAI User" = "5e0bd9bd-7b93-4f28-af87-19fc36ad61bd"
    "Cognitive Services User"        = "a97b65f3-24c7-4388-baec-2e87135dc908"
    "Foundry User"                   = "53ca6127-db72-4b80-b1b0-d745d6d5456d"
    "Search Index Data Reader"       = "1407120a-92aa-4202-b7e9-c0e197c71c8f"
    "Search Index Data Contributor"  = "8ebe5a00-799e-43f5-93ac-243d3dce84a7"
    "Search Service Contributor"     = "7ca78c08-252a-4471-8644-bb5ff32d4ba0"
    "Container Apps Contributor"     = "358470bc-b998-42bd-ab17-a7e34c199c0f"
    "Log Analytics Reader"           = "73c42c96-874c-492b-b04d-ab87d138a893"
    "Monitoring Metrics Publisher"   = "3913510d-42f4-4e42-8a64-420c390055eb"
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

variable "required_checks" {
  description = <<-EOT
    Checks a pull request must pass before it merges into main: the job names
    of the pipeline (llm-ci-cd.yml) and of the Terraform workflow
    (terraform.yml). Rename a job, rename it here.
  EOT
  type        = list(string)
  default     = ["Lint & tests", "Index (build and retrieval gate)", "Evaluation gate", "terraform-ok"]

  validation {
    condition     = length(var.required_checks) >= 1
    error_message = "At least one check must be required."
  }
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
