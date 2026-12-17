variable "accounts" {
  description = "AWS account IDs (ACCOUNTS, set by bootstrap)."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "gitops_repository" {
  description = "The GitOps repository Argo CD reads (GITOPS_REPOSITORY, set by bootstrap)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "ca-central-1"
}
