variable "app_repository" {
  description = "The application repository (the DevOps · Scale-up pipeline). IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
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

variable "ecr_repository_name" {
  description = "ECR repository for the application image (ECR_REPOSITORY)."
  type        = string
  default     = "app"
}

variable "image_retention_count" {
  description = "Images kept in ECR. Production may run an image weeks old; keep enough to roll back to it."
  type        = number
  default     = 100

  validation {
    condition     = var.image_retention_count >= 30
    error_message = "Keep at least 30 images: a rollback target must still exist."
  }
}

variable "oidc_provider_arn" {
  description = "GitHub OIDC provider of the account (bootstrap output; AWS_OIDC_PROVIDER_ARN)."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Platform permissions boundary (bootstrap output; AWS_BOUNDARY_ARN)."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "ca-central-1"
}

variable "required_check" {
  description = "Status check that must pass before a pull request merges into main: the pipeline's aggregate job."
  type        = string
  default     = "ci-ok"
}

variable "subject_format" {
  description = "Format of the application repository's OIDC `sub` claim: \"immutable\" or \"legacy\"."
  type        = string
  default     = "immutable"
}
