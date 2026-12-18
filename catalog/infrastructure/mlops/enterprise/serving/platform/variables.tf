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
  description = "Region of the cluster (GCP_REGION)."
  type        = string
  default     = "northamerica-northeast1"
}

variable "ml_repository" {
  description = "ML_REPOSITORY from bootstrap/: its owner is the organisation the runners register in."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "runner_image" {
  description = "actions-runner image (GitHub), pulled through the ml project's `ghcr` cache: path, tag for people, digest for the machine."
  type = object({
    path   = string
    tag    = string
    digest = string
  })
  default = {
    path   = "actions/actions-runner"
    tag    = "2.339.1"
    digest = "sha256:c42d2486c3e48af611257202bf1616cceaa916d5b56d5a1c84a5a138d206e84f"
  }

  validation {
    condition     = can(regex("^sha256:[0-9a-f]{64}$", var.runner_image.digest))
    error_message = "Pin the image by its sha256 digest."
  }
}

variable "runner_app" {
  description = "GitHub App of the serving cluster's controller (organisation permission Self-hosted runners: read and write). Identifiers only; its private key goes to Secret Manager (README §6.3). Not the training cluster's App."
  type = object({
    id              = string
    installation_id = string
  })
}

variable "gitops_repository" {
  description = "GITOPS_REPOSITORY from bootstrap/: the repository Argo CD reads, same owner as the ML repository."
  type        = string
}

variable "app" {
  description = "The model application: the GitOps repository's apps/<app>/overlays/<env>, deployed to namespace <app>-<env>."
  type        = string
  default     = "churn"
}

variable "argocd" {
  description = "Chart versions: Argo CD itself and argocd-apps (its projects and applications), both from the Argo project's OCI registry."
  type = object({
    chart_version      = string
    apps_chart_version = string
  })
  default = {
    chart_version      = "10.20.12" # Argo CD v3.6.6
    apps_chart_version = "2.0.10"
  }
}
