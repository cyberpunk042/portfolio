variable "environment" {
  description = "staging or production: the name of the ML repository's GitHub environment, and part of every name here."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be staging or production."
  }
}

variable "project_id" {
  description = "The environment's project."
  type        = string
}

variable "region" {
  description = "Region of the service and the prediction dataset."
  type        = string
}

variable "service_name" {
  description = "Cloud Run service name (CLOUD_RUN_SERVICE), e.g. churn-staging and churn as in the pipeline README."
  type        = string
}

variable "runtime_service_account" {
  description = "Email of the identity the service runs as (bootstrap/, naming contract)."
  type        = string
}

variable "deploy_service_account" {
  description = "Email of this environment's deployer (bootstrap/, naming contract)."
  type        = string
}

variable "ml_repository" {
  description = "The ML repository whose GitHub environment this module manages."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "reviewers" {
  description = "Required reviewers of the GitHub environment (team and user IDs), or null for none."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })
  default = null
}

variable "max_instances" {
  description = "Upper bound on instances: a cost ceiling as much as a capacity setting."
  type        = number
  default     = 10

  validation {
    condition     = var.max_instances >= 1 && var.max_instances <= 100
    error_message = "max_instances must be between 1 and 100."
  }
}

variable "public" {
  description = "Allow unauthenticated requests. The pipeline's smoke test calls the candidate revision without credentials."
  type        = bool
  default     = true
}

variable "prediction_retention_days" {
  description = "Days a day's predictions are kept (partition expiration)."
  type        = number
  default     = 90

  validation {
    condition     = var.prediction_retention_days >= 1 && var.prediction_retention_days <= 3650
    error_message = "prediction_retention_days must be between 1 and 3650."
  }
}
