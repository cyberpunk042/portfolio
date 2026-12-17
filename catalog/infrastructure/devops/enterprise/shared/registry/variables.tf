variable "accounts" {
  description = "AWS account IDs (ACCOUNTS, set by bootstrap): shared hosts the registry; staging and production pull from it."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "app_repository" {
  description = "The application monorepo whose main branch builds and pushes images (APP_REPOSITORY, set by bootstrap)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "image_retention_count" {
  description = "Images kept per service. Production may run an image weeks old; keep enough to roll back to it."
  type        = number
  default     = 200

  validation {
    condition     = var.image_retention_count >= 30
    error_message = "Keep at least 30 images: a rollback target must still exist."
  }
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "ca-central-1"
}

variable "subject_format" {
  description = "Format of the application repository's OIDC `sub` claim (OIDC_SUBJECT_FORMAT)."
  type        = string
  default     = "immutable"
}
