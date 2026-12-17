variable "accounts" {
  description = "AWS account IDs (ACCOUNTS, set by bootstrap)."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "argocd_rbac" {
  description = "Identity Center groups mapped to Argo CD's global roles (terraform.tfvars)."
  type = list(object({
    role = string
    identities = list(object({
      id   = string
      type = string
    }))
  }))
}

variable "break_glass_role_arns" {
  description = "Incident roles with cluster-admin besides Terraform (terraform.tfvars)."
  type        = list(string)
  default     = []
}

variable "identity_center" {
  description = "The organisation's IAM Identity Center instance (terraform.tfvars)."
  type = object({
    instance_arn = string
    region       = string
  })
}

variable "infra_repository" {
  description = "This repository (INFRA_REPOSITORY, set by bootstrap): the in-VPC runner takes its jobs."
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
