variable "infra_repository" {
  description = "This repository (the infrastructure code); its workflows impersonate the Terraform identities. IDs: gh api repos/OWNER/REPO --jq '{id: .id, owner_id: .owner.id}'"
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.infra_repository.owner_id > 0 && var.infra_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }
}

variable "ml_repository" {
  description = "The ML repository (the MLOps · Enterprise pipeline); its workflows impersonate the reader, trainer and builder identities. Same organisation as infra_repository: one owner ID is trusted, and its runner groups are created in that organisation."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })

  validation {
    condition     = var.ml_repository.owner_id > 0 && var.ml_repository.id > 0
    error_message = "Give the numeric owner and repository IDs."
  }

  validation {
    condition     = var.ml_repository.owner_id == var.infra_repository.owner_id
    error_message = "Both repositories must belong to the same owner: the provider trusts one owner ID."
  }
}

variable "gitops_repository" {
  description = "Name of the GitOps repository (same owner) that Argo CD reads and the pipeline commits to: GITOPS_REPOSITORY of both repositories."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.gitops_repository))
    error_message = "A repository name, without the owner."
  }
}

variable "projects" {
  description = <<-EOT
    Project IDs, one per trust boundary:
      security  Cloud KMS keys, Terraform state, the identity pool and the Terraform identities
      ml        registry, DVC remote, MLflow (Cloud Run, Cloud SQL), inference samples
      training  the GKE cluster that runs pull-request training jobs
      serving   the GKE cluster that serves models (staging and production namespaces)
    training and serving must differ from each other and from ml: every cluster of a project shares one Workload Identity pool, and the cluster that runs pull-request code must share nothing with the one that serves.
  EOT
  type = object({
    security = string
    ml       = string
    training = string
    serving  = string
  })

  validation {
    condition     = length(distinct(values(var.projects))) == 4
    error_message = "Use four different projects: the separation between them is the point of this tier."
  }
}

variable "change_approvers" {
  description = "Who approves production infrastructure changes (infra-ml, infra-serving): GitHub team and user IDs. At least one. Published as CHANGE_APPROVERS."
  type = object({
    teams = optional(list(number), [])
    users = optional(list(number), [])
  })

  validation {
    condition     = length(var.change_approvers.teams) + length(var.change_approvers.users) > 0
    error_message = "Production changes need at least one approver."
  }
}

variable "region" {
  description = "Region of the key ring, the state bucket and every regional resource. CMEK keys must be in the location of the data they protect."
  type        = string
  default     = "northamerica-northeast1"
}

variable "state_bucket" {
  description = "Name of the Terraform state bucket this root creates (globally unique), in the security project."
  type        = string
}

variable "kms_protection_level" {
  description = "Protection level of every key: SOFTWARE, or HSM (FIPS 140-2 Level 3, billed per key version). Changing it creates new keys."
  type        = string
  default     = "SOFTWARE"

  validation {
    condition     = contains(["SOFTWARE", "HSM"], var.kms_protection_level)
    error_message = "SOFTWARE or HSM."
  }
}

variable "subject_format" {
  description = "Format of both repositories' OIDC `sub` claim: \"immutable\" (repositories created after 2026-07-15, or opted in) or \"legacy\". The apply and trainer identities trust exact subjects, so this must match what the tokens carry."
  type        = string
  default     = "immutable"

  validation {
    condition     = contains(["immutable", "legacy"], var.subject_format)
    error_message = "subject_format must be \"immutable\" or \"legacy\"."
  }
}
