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
  description = "Region of the cluster (GCP_REGION); the cluster's key is in the same region."
  type        = string
  default     = "northamerica-northeast1"
}

variable "address_plan" {
  description = "Node, Pod and Service ranges of the training VPC. They must not overlap the serving and ml VPCs' if the networks are ever connected."
  type = object({
    nodes    = string
    pods     = string
    services = string
  })
  default = {
    nodes    = "10.10.0.0/20"
    pods     = "10.12.0.0/14"
    services = "10.16.0.0/20"
  }
}

variable "gpu" {
  description = "The training runners' nodes: machine type, accelerator and how many may run at once. One runner per node (it asks for every GPU of the node). Check that the region's zones offer the accelerator."
  type = object({
    machine_type = string
    type         = string
    count        = number
    max_nodes    = number
  })
  default = {
    machine_type = "g2-standard-8" # 8 vCPU, 32 GB
    type         = "nvidia-l4"
    count        = 1
    max_nodes    = 4
  }
}
