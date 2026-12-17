# Shared identifiers, passed by the workflow as TF_VAR_* from the variables
# bootstrap/ sets on this repository.

variable "app_repository" {
  description = "The application repository (APP_REPOSITORY)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "production_reviewers" {
  description = "Required reviewers of production deployments (PRODUCTION_REVIEWERS, set by bootstrap)."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })
}

variable "region" {
  description = "AWS region (AWS_REGION)."
  type        = string
  default     = "ca-central-1"
}

variable "subject_format" {
  description = "Format of the OIDC `sub` claim (OIDC_SUBJECT_FORMAT)."
  type        = string
  default     = "immutable"
}
