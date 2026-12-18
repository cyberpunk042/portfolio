variable "project_id" {
  description = "Project of the cluster. One cluster per project: its Workload Identity pool (PROJECT_ID.svc.id.goog) is shared by every cluster of the project."
  type        = string
}

variable "region" {
  description = "Region of the regional cluster: the control plane and nodes span its zones."
  type        = string
}

variable "name" {
  description = "Cluster name."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,39}$", var.name))
    error_message = "Lowercase letters, digits and hyphens, starting with a letter, at most 40 characters."
  }
}

variable "network" {
  description = "VPC and subnet (modules/network outputs), and the names of the subnet's Pod and Service secondary ranges."
  type = object({
    network        = string
    subnetwork     = string
    pods_range     = string
    services_range = string
  })
}

variable "kms_key" {
  description = "Cloud KMS key (projects/.../cryptoKeys/...) that encrypts Kubernetes Secrets in etcd and every node's boot disk. The project's GKE and Compute Engine agents must already hold it (bootstrap/kms.tf)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key))
    error_message = "A Cloud KMS key ID: projects/P/locations/L/keyRings/R/cryptoKeys/K."
  }
}

variable "node_service_account" {
  description = "Email of the service account every node runs as (bootstrap: gke-nodes@<project>)."
  type        = string
}

variable "release_channel" {
  description = "GKE release channel: versions and upgrades come from it."
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["RAPID", "REGULAR", "STABLE"], var.release_channel)
    error_message = "RAPID, REGULAR or STABLE."
  }
}

variable "min_master_version" {
  description = "Lowest control-plane version accepted at creation. 1.36 creates a cluster without a default node pool (google provider: initial_node_count omitted, from 1.36.4-gke.1469000) and supports secret synchronisation (from 1.33)."
  type        = string
  default     = "1.36"
}

variable "node_pools" {
  description = <<-EOT
    Node pools by name. Sizes are totals for the region (all zones together).
      machine_type   e.g. e2-standard-4, g2-standard-8 (L4)
      min_nodes      0 lets the pool scale to zero when nothing needs it
      gpu            accelerator type and count per node; GKE installs the driver and taints the nodes nvidia.com/gpu=present:NoSchedule
      taints         dedicated pools: only Pods that tolerate them land there
      zones          to pin a pool to zones that have its accelerator
  EOT
  type = map(object({
    machine_type = string
    min_nodes    = number
    max_nodes    = number
    disk_size_gb = optional(number, 100)
    labels       = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
    gpu = optional(object({
      type  = string
      count = number
    }))
    zones = optional(list(string))
  }))

  validation {
    condition     = alltrue([for p in values(var.node_pools) : p.min_nodes >= 0 && p.max_nodes >= p.min_nodes && p.max_nodes > 0])
    error_message = "0 <= min_nodes <= max_nodes, and max_nodes > 0."
  }

  validation {
    condition     = alltrue([for p in values(var.node_pools) : alltrue([for t in p.taints : contains(["NO_SCHEDULE", "PREFER_NO_SCHEDULE", "NO_EXECUTE"], t.effect)])])
    error_message = "Taint effects are NO_SCHEDULE, PREFER_NO_SCHEDULE or NO_EXECUTE."
  }

  validation {
    condition     = anytrue([for p in values(var.node_pools) : p.min_nodes > 0 && p.gpu == null && length(p.taints) == 0])
    error_message = "At least one untainted pool without GPUs and min_nodes > 0 is needed for system Pods (DNS, metrics, controllers)."
  }
}

variable "maintenance_window" {
  description = "When GKE may upgrade the control plane and nodes: an RFC 5545 recurrence and a window of at least 4 hours over 32 days. Times in UTC."
  type = object({
    start_time = string
    end_time   = string
    recurrence = string
  })
  default = {
    start_time = "2026-01-03T05:00:00Z"
    end_time   = "2026-01-03T11:00:00Z"
    recurrence = "FREQ=WEEKLY;BYDAY=SA,SU"
  }
}
