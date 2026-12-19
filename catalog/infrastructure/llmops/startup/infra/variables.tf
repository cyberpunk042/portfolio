variable "subscription_id" {
  description = "Azure subscription (bootstrap output github_variables.AZURE_SUBSCRIPTION_ID)."
  type        = string
}

variable "tenant_id" {
  description = "Entra ID tenant (bootstrap output github_variables.AZURE_TENANT_ID)."
  type        = string
}

variable "name" {
  description = "The same short name as the bootstrap's."
  type        = string
  default     = "assistant"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "name must be 3-12 lowercase letters and digits, starting with a letter."
  }
}

variable "resource_group_name" {
  description = "The application's resource group, created by the bootstrap."
  type        = string
}

variable "api_client_id" {
  description = "Client ID of the assistant's API application (bootstrap output api_client_id)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.api_client_id))
    error_message = "api_client_id must be a GUID."
  }
}

variable "unique_suffix" {
  description = <<-EOT
    Lowercase letters and digits appended to the names that must be unique
    across Azure: the Foundry resource's subdomain and the registry.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{4,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 4-8 lowercase letters and digits."
  }
}

variable "models" {
  description = <<-EOT
    The two model deployments. The judge is separate so that changing the
    assistant's model never changes how answers are scored. Versions are
    pinned and never upgraded automatically. List what a region offers with:
      az cognitiveservices model list --location <region> -o table
    capacity is in units of 1,000 tokens per minute.
  EOT
  type = object({
    chat = object({
      name     = string
      version  = string
      sku      = optional(string, "GlobalStandard")
      capacity = number
    })
    judge = object({
      name      = string
      version   = string
      sku       = optional(string, "GlobalStandard")
      capacity  = number
      reasoning = bool
    })
  })
  default = {
    chat  = { name = "gpt-5-mini", version = "2025-08-07", capacity = 50 }
    judge = { name = "gpt-5.1", version = "2025-11-13", capacity = 50, reasoning = true }
  }

  validation {
    condition     = alltrue([for m in [var.models.chat, var.models.judge] : m.version != "" && m.capacity >= 1])
    error_message = "Every deployment needs an explicit version and a capacity of at least 1."
  }
}

variable "max_replicas" {
  description = "Upper bound on running copies of the assistant: a cost ceiling as much as a scale limit."
  type        = number
  default     = 3

  validation {
    condition     = var.max_replicas >= 1 && var.max_replicas <= 10
    error_message = "max_replicas must be between 1 and 10 at this tier."
  }
}

variable "placeholder_image" {
  description = <<-EOT
    The image of the container app's first revision, before the pipeline
    releases the assistant. It never receives a release's traffic: the
    pipeline replaces it on its first run on main (README §4).
  EOT
  type        = string
  default     = "mcr.microsoft.com/k8se/quickstart:latest"
}

variable "extra_allowed_clients" {
  description = "Client IDs of other applications allowed to call the API, besides the evaluation identity. Each also needs the Assistant.Ask app role in Entra ID."
  type        = list(string)
  default     = []
}

variable "budget" {
  description = "Monthly budget alert for the resource group, in the billing currency."
  type = object({
    amount         = number
    start_date     = string
    contact_emails = list(string)
  })

  validation {
    condition     = var.budget.amount > 0 && length(var.budget.contact_emails) > 0
    error_message = "The budget needs a positive amount and at least one contact."
  }

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-01T00:00:00Z$", var.budget.start_date))
    error_message = "start_date must be the first day of a month, e.g. 2027-01-01T00:00:00Z."
  }
}

variable "log_retention_days" {
  description = "Days the container logs are kept. They hold no question or answer text (the service never logs it)."
  type        = number
  default     = 30

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 730
    error_message = "log_retention_days must be between 30 and 730."
  }
}

variable "tags" {
  description = "Tags added to every resource that supports them."
  type        = map(string)
  default     = {}
}
