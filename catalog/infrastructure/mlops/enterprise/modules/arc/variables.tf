variable "project" {
  description = "The cluster's project: ID and number. The App's secrets live there, and its Workload Identity pool names the Kubernetes service account that reads them."
  type = object({
    id     = string
    number = string
  })
}

variable "region" {
  description = "Region of the cluster: secret versions are replicated there only (secret synchronisation needs them in the cluster's region)."
  type        = string
}

variable "kms_key" {
  description = "Cloud KMS key that encrypts the App's secrets: the cluster's key. The project's Secret Manager agent must hold it (bootstrap/kms.tf)."
  type        = string
}

variable "release_namespace" {
  description = "Namespace that holds the Helm release records, and nothing else: the plan identity may read Secrets there (README §4)."
  type        = string
}

variable "github_config_url" {
  description = "Where runners register: the organisation, https://github.com/<org>."
  type        = string

  validation {
    condition     = can(regex("^https://github\\.com/[A-Za-z0-9-]+$", var.github_config_url))
    error_message = "An organisation URL: https://github.com/<org>."
  }
}

variable "github_app" {
  description = "The GitHub App the controller authenticates as (organisation permission Self-hosted runners: read and write). Identifiers only: the private key is added to Secret Manager by an administrator (README §6.3), never through Terraform."
  type = object({
    id              = string # App ID or client ID
    installation_id = string
  })
}

variable "scale_set" {
  description = <<-EOT
    The runner scale set.
      name     registered name, also a label
      group    organisation runner group (ml/github creates it)
      labels   extra labels; a job's `runs-on` labels must all be among them (or be the name)
      min/max  idle runners kept warm, and the ceiling
  EOT
  type = object({
    name   = string
    group  = string
    labels = list(string)
    min    = optional(number, 0)
    max    = number
  })

  validation {
    condition     = var.scale_set.min >= 0 && var.scale_set.max >= var.scale_set.min && var.scale_set.max > 0
    error_message = "0 <= min <= max, max > 0."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,30}$", var.scale_set.name))
    error_message = "Lowercase letters, digits and hyphens, starting with a letter, at most 31 characters."
  }
}

variable "runner" {
  description = <<-EOT
    The runner Pod.
      image             actions-runner image, by digest
      kubernetes_api    mount a service account token (the runner calls the Kubernetes API with its own RBAC)
      node_selector     node labels the Pod requires
      tolerations       taints it tolerates (dedicated pools, GPU nodes)
      requests/limits   container resources; "nvidia.com/gpu" in limits asks for GPUs
  EOT
  type = object({
    image          = string
    kubernetes_api = optional(bool, false)
    node_selector  = optional(map(string), {})
    tolerations = optional(list(object({
      key      = string
      operator = optional(string, "Equal")
      value    = optional(string)
      effect   = string
    })), [])
    requests = optional(map(string), { cpu = "1", memory = "2Gi" })
    limits   = optional(map(string), { memory = "4Gi" })
  })

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.runner.image))
    error_message = "Pin the runner image by digest."
  }
}

variable "controller" {
  description = "The controller: chart version and image (by digest). One controller per cluster, watching the runner namespace only."
  type = object({
    chart_version = string
    image         = string
    tag           = string
  })
  default = {
    chart_version = "0.15.1"
    image         = "ghcr.io/actions/gha-runner-scale-set-controller"
    tag           = "0.15.1@sha256:4b51a20db717b194e2f3fa96cfe2ddcb21602811f79053c75fd1a383517b9f90"
  }

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.controller.tag))
    error_message = "Pin the controller image by digest (tag@sha256:...)."
  }
}

variable "namespaces" {
  description = "Namespaces of the controller (and its listener) and of the runners."
  type = object({
    controller = optional(string, "arc-system")
    runners    = optional(string, "arc-runners")
  })
  default = {}
}
