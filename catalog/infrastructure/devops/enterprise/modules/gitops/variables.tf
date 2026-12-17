variable "cluster_arn" {
  description = "ARN of the cluster Argo CD runs on: the managed capability registers clusters by ARN, never by API URL."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:eks:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+$", var.cluster_arn))
    error_message = "cluster_arn is an EKS cluster ARN."
  }
}

variable "environment" {
  description = "staging or production: the overlays Argo CD reads (apps/*/overlays/<environment>) and the AppProject's name."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment is staging or production."
  }
}

variable "github_connection_arn" {
  description = "The account's CodeConnections connection to GitHub; Argo CD reads the GitOps repository through it."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:(codeconnections|codestar-connections):[a-z0-9-]+:[0-9]{12}:connection/[0-9a-f-]+$", var.github_connection_arn))
    error_message = "github_connection_arn is a CodeConnections connection ARN."
  }
}

variable "gitops_repository" {
  description = "The GitOps repository (owner and name)."
  type = object({
    owner = string
    name  = string
  })
}

variable "quota" {
  description = "ResourceQuota `hard` values of each application namespace."
  type        = map(string)
}

variable "services" {
  description = "The application's services (services.yaml)."
  type        = list(string)

  validation {
    condition     = alltrue([for s in var.services : can(regex("^[a-z][a-z0-9-]{1,38}[a-z0-9]$", s))])
    error_message = "Service names are DNS labels."
  }
}
