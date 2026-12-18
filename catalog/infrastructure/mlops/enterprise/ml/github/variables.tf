variable "projects" {
  description = "GCP_PROJECTS from bootstrap/: ID and number of the security, ml, training and serving projects."
  type = object({
    security = object({ id = string, number = string })
    ml       = object({ id = string, number = string })
    training = object({ id = string, number = string })
    serving  = object({ id = string, number = string })
  })
}

variable "region" {
  description = "Region of every regional resource (GCP_REGION)."
  type        = string
  default     = "northamerica-northeast1"
}

variable "ml_repository" {
  description = "ML_REPOSITORY from bootstrap/: the repository whose settings this root manages. Its owner is the organisation the runner groups belong to."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "gitops_repository" {
  description = "GITOPS_REPOSITORY from bootstrap/: the repository Argo CD reads and the pipeline commits to."
  type        = string
}

variable "workload_identity_provider" {
  description = "GCP_WIF_PROVIDER from bootstrap/; published to the ML repository as the same variable."
  type        = string

  validation {
    condition     = can(regex("^projects/[0-9]+/locations/global/workloadIdentityPools/[^/]+/providers/[^/]+$", var.workload_identity_provider))
    error_message = "Use the provider's full resource name, starting with projects/<project number>/."
  }
}

variable "gitops_app_client_id" {
  description = "Client ID of the GitHub App the pipeline commits to the GitOps repository with (Contents: read and write, on that repository only). Its private key is the repository secret GITOPS_APP_PRIVATE_KEY, set by an administrator (README §6.4), never through Terraform."
  type        = string

  validation {
    condition     = can(regex("^Iv[0-9A-Za-z.]+$", var.gitops_app_client_id))
    error_message = "A GitHub App client ID (starts with Iv)."
  }
}

variable "model_risk_reviewers" {
  description = "Who approves a model in the `model-risk-review` environment: the model risk team, as GitHub team and user IDs. At least one."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.model_risk_reviewers.teams) + length(var.model_risk_reviewers.users) > 0
    error_message = "model-risk-review needs at least one reviewer."
  }
}

variable "require_gpu" {
  description = "ML_REQUIRE_GPU: the train job fails if the runner has no GPU. The example model does not need one; the runner group provides it (pipeline README §3.2)."
  type        = bool
  default     = true
}

variable "required_checks" {
  description = "Checks the ML repository's main ruleset requires: the pipeline's job names (ml-ci.yml)."
  type        = list(string)
  default     = ["Lint & tests", "Reproduce, compare with champion, fairness"]
}
