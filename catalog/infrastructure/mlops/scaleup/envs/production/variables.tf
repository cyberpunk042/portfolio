variable "projects" {
  description = "GCP_PROJECTS from bootstrap/: ID and number of the shared, staging and production projects."
  type = object({
    shared     = object({ id = string, number = string })
    staging    = object({ id = string, number = string })
    production = object({ id = string, number = string })
  })
}

variable "region" {
  description = "Region of the service and its prediction dataset (GCP_REGION)."
  type        = string
  default     = "northamerica-northeast1"
}

variable "ml_repository" {
  description = "ML_REPOSITORY from bootstrap/: the repository whose GitHub environment this root manages."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "runtime_account_prefix" {
  description = "Must equal bootstrap/'s runtime_account_prefix: the runtime identity is <prefix>-<environment>-run."
  type        = string
  default     = "churn"
}

variable "production_reviewers" {
  description = "PRODUCTION_REVIEWERS from bootstrap/: who approves a model before it reaches production."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.production_reviewers.teams) + length(var.production_reviewers.users) > 0
    error_message = "production needs at least one reviewer."
  }
}
