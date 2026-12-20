variable "environment" {
  description = "Which environment this is."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be \"staging\" or \"production\"."
  }
}

variable "name" {
  description = "The same short name as the bootstrap's."
  type        = string
}

variable "unique_suffix" {
  description = "The same suffix as the bootstrap's."
  type        = string
}

variable "shared" {
  description = <<-EOT
    What this environment uses from the shared subscription, out of
    tf-apply's reach (it has Reader there): the three identities of the
    environment, which this module grants roles to, and the registry the
    app pulls from. The root reads them (environments/*/main.tf).
  EOT
  type = object({
    identities = object({
      ci      = object({ id = string, principal_id = string, client_id = string })
      deploy  = object({ id = string, principal_id = string, client_id = string })
      runtime = object({ id = string, principal_id = string, client_id = string })
    })
    registry_login_server = string
  })
}

variable "tenant_id" {
  description = "Entra ID tenant: the issuer of every token the gateway and the app accept."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.tenant_id))
    error_message = "tenant_id must be a GUID."
  }
}

variable "api_client_id" {
  description = "Client ID of this environment's API application (bootstrap output api_client_ids)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.api_client_id))
    error_message = "api_client_id must be a GUID."
  }
}

variable "models" {
  description = <<-EOT
    The three model deployments. The judge is separate so that changing the
    assistant's model never changes how answers are scored; the embedding
    model is pinned because changing it changes every vector (a new index,
    pipeline README §3.1). Versions never upgrade automatically. List what a
    region offers with:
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
      name     = string
      version  = string
      sku      = optional(string, "GlobalStandard")
      capacity = number
    })
    embedding = object({
      name     = string
      version  = string
      sku      = optional(string, "GlobalStandard")
      capacity = number
    })
  })
  default = {
    chat      = { name = "gpt-5-mini", version = "2025-08-07", capacity = 50 }
    judge     = { name = "gpt-5.1", version = "2025-11-13", capacity = 50 }
    embedding = { name = "text-embedding-3-small", version = "1", capacity = 50 }
  }

  validation {
    condition     = alltrue([for m in values(var.models) : m.version != "" && m.capacity >= 1])
    error_message = "Every deployment needs an explicit version and a capacity of at least 1."
  }

  validation {
    condition     = var.models.embedding.name == "text-embedding-3-small"
    error_message = "The pipeline's index/config.yaml names text-embedding-3-small (1,536 dimensions); change both together."
  }
}

variable "search" {
  description = <<-EOT
    Azure AI Search. replicas: 2 or more for the read availability SLA.
    semantic_ranker: "free" (1,000 semantic queries a month) or "standard"
    (pay per query beyond that).
  EOT
  type = object({
    sku             = optional(string, "basic")
    replicas        = optional(number, 1)
    semantic_ranker = optional(string, "free")
  })
  default = {}

  validation {
    condition     = contains(["basic", "standard"], var.search.sku) && var.search.replicas >= 1 && var.search.replicas <= 3
    error_message = "search.sku is basic or standard, with 1 to 3 replicas at this tier."
  }

  validation {
    condition     = contains(["free", "standard"], var.search.semantic_ranker)
    error_message = "search.semantic_ranker is free or standard: the retriever always uses the semantic ranker."
  }
}

variable "gateway" {
  description = <<-EOT
    API Management: the tier, the publisher contact Azure requires, and
    whether its public endpoint still answers.
      sku                    Standard v2 or Premium v2: the LLM policies need
                             a v2 tier, and outbound virtual network
                             integration needs Standard v2 or above
      public_network_access  true for the first apply only. Azure accepts
                             disabling it only once the gateway's private
                             endpoint exists, so a new environment is applied
                             twice (README §6.4); false from then on
  EOT
  type = object({
    sku                   = string
    publisher_name        = string
    publisher_email       = string
    public_network_access = optional(bool, false)
  })

  validation {
    condition     = can(regex("^(StandardV2|PremiumV2)_[0-9]+$", var.gateway.sku))
    error_message = "gateway.sku must be StandardV2_n or PremiumV2_n: virtual network integration needs one."
  }
}

variable "content_safety" {
  description = <<-EOT
    The gateway's own check, before any screened model call (policies/
    llm.xml.tftpl): Prompt Shields on the question and the retrieved
    sources, and the four harm categories on the whole user message.
      harm_severity  the severity from which a question is refused, on
                     Content Safety's four-level scale: 2 low, 4 medium,
                     6 high. 4 matches the deployments' content filter
  EOT
  type = object({
    harm_severity = optional(number, 4)
  })
  default = {}

  validation {
    condition     = contains([2, 4, 6], var.content_safety.harm_severity)
    error_message = "content_safety.harm_severity is 2, 4 or 6."
  }
}

variable "chat_candidate" {
  description = <<-EOT
    A new chat model version, deployed next to the current one as
    "chat-candidate", under the same content filter, while the model-upgrade
    workflow compares the two (pipeline README §3.6). Staging only; null
    when no upgrade is in progress.
  EOT
  type = object({
    name     = string
    version  = string
    sku      = optional(string, "GlobalStandard")
    capacity = number
  })
  default = null

  validation {
    condition     = var.chat_candidate == null || var.environment == "staging"
    error_message = "A candidate model is deployed in staging only; production changes model through a reviewed upgrade."
  }

  validation {
    condition     = var.chat_candidate == null || try(var.chat_candidate.version != "" && var.chat_candidate.capacity >= 1, false)
    error_message = "The candidate needs an explicit version and a capacity of at least 1."
  }
}

variable "token_limits" {
  description = <<-EOT
    Tokens per minute, and per month, the gateway allows each caller (pipeline
    README §3.7). One counter per client application:
      app    the assistant itself, all its users together
      ci     the pipeline's evaluation identity
      other  any client in extra_gateway_clients
    A caller over its limit gets 429 with Retry-After, before the model is
    called.
  EOT
  type = object({
    app   = object({ per_minute = number, per_month = number })
    ci    = object({ per_minute = number, per_month = number })
    other = object({ per_minute = number, per_month = number })
  })
  default = {
    app   = { per_minute = 40000, per_month = 20000000 }
    ci    = { per_minute = 40000, per_month = 10000000 }
    other = { per_minute = 5000, per_month = 1000000 }
  }

  validation {
    condition     = alltrue([for l in values(var.token_limits) : l.per_minute >= 1000 && l.per_month >= l.per_minute])
    error_message = "Each limit needs at least 1,000 tokens a minute, and a monthly quota no smaller than that."
  }
}

variable "extra_gateway_clients" {
  description = "Client IDs of other applications allowed to call the models through the gateway. They share the \"other\" token limit."
  type        = list(string)
  default     = []
}

variable "extra_api_clients" {
  description = "Client IDs of other applications allowed to call the assistant's API. Each also needs the Assistant.Ask app role in Entra ID."
  type        = list(string)
  default     = []
}

variable "replicas" {
  description = "Running copies of the assistant. min 0 scales to zero when idle (a cold start on the next request)."
  type        = object({ min = number, max = number })
  default     = { min = 0, max = 3 }

  validation {
    condition     = var.replicas.min >= 0 && var.replicas.max >= max(1, var.replicas.min) && var.replicas.max <= 10
    error_message = "replicas: 0 <= min <= max <= 10, and max >= 1."
  }
}

variable "placeholder_image" {
  description = <<-EOT
    The image of the container app's first revision, before the pipeline
    releases the assistant. The release script replaces it on the first run
    on main, and Terraform never sets the image again (README §3.8). Pulled
    from Microsoft's public registry through the environment's own outbound
    address.
  EOT
  type        = string
  default     = "mcr.microsoft.com/k8se/quickstart:latest"
}

variable "log_retention_days" {
  description = <<-EOT
    Days the logs are kept, sampled traces included: the redacted questions
    and answers that the trace evaluation reads (pipeline README §3.6).
  EOT
  type        = number
  default     = 30

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 90
    error_message = "log_retention_days must be between 30 and 90: traces are personal data, kept only as long as they are useful."
  }
}

variable "budget" {
  description = "Monthly budget alert for the environment's resource group, in the billing currency."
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

variable "tags" {
  description = "Tags added to every resource that supports them."
  type        = map(string)
  default     = {}
}
