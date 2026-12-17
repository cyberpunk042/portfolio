variable "app_repository" {
  description = "The application repository: its `name` environment gets the deploy role and variables."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "app_url" {
  description = "Public URL of the application in this environment (APP_URL), shown on the deployment."
  type        = string

  validation {
    condition     = startswith(var.app_url, "https://")
    error_message = "app_url must be an https:// URL."
  }
}

variable "deletion_protection" {
  description = "Refuse deletion of the cluster through the EKS API."
  type        = bool
}

variable "kubernetes_version" {
  description = "Kubernetes minor version of the cluster."
  type        = string
}

variable "name" {
  description = "Environment name: the GitHub environment, the cluster (EKS_CLUSTER) and the `environment` tag."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.name))
    error_message = "Lower-case letters, digits and dashes."
  }
}

variable "namespace" {
  description = "Kubernetes namespace the deploy role may edit (created by the cluster root)."
  type        = string
  default     = "app"
}

variable "public_access_cidrs" {
  description = "Networks allowed to reach the cluster's public API endpoint."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "reviewers" {
  description = "Required reviewers of deployments (GitHub team and user IDs), or null for none. Self-review is refused when set."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })
  default = null
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all zones (staging) or one per zone (production)."
  type        = bool
}

variable "subject_format" {
  description = "Format of the application repository's OIDC `sub` claim."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR of this environment; distinct per environment so they can be peered later."
  type        = string
}
