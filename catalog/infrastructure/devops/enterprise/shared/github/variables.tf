variable "accounts" {
  description = "AWS account IDs (ACCOUNTS, set by bootstrap): the registry and build role are in the shared-services account."
  type = object({
    shared     = string
    staging    = string
    production = string
  })
}

variable "app_repository" {
  description = "The application monorepo (APP_REPOSITORY, set by bootstrap)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "change_approvers" {
  description = "Who approves production deployments: GitHub team and user IDs (CHANGE_APPROVERS, set by bootstrap)."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.change_approvers.teams) + length(var.change_approvers.users) > 0
    error_message = "production needs at least one approver."
  }
}

variable "gitops_app" {
  description = "The GitHub App that writes to the GitOps repository (README §6.4): its client ID (GITOPS_APP_CLIENT_ID of the pipeline) and its numeric App ID (the only actor that may push to the GitOps repository's main). Not secrets."
  type = object({
    client_id = string
    app_id    = number
  })
}

variable "gitops_repository" {
  description = "The GitOps repository (GITOPS_REPOSITORY, set by bootstrap)."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.gitops_repository.owner == var.app_repository.owner
    error_message = "The pipeline addresses the GitOps repository by name, under the application repository's owner."
  }
}

variable "region" {
  description = "AWS region of the registry."
  type        = string
  default     = "ca-central-1"
}

variable "required_check" {
  description = "Status check that must pass, in the merge queue, before a change lands on the application's main: the pipeline's aggregate job."
  type        = string
  default     = "ci-gate"
}
