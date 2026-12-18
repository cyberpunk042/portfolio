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
  description = "Node, Pod and Service ranges of the serving VPC. They must not overlap the training and ml VPCs' if the networks are ever connected."
  type = object({
    nodes    = string
    pods     = string
    services = string
  })
  default = {
    nodes    = "10.20.0.0/20"
    pods     = "10.24.0.0/14"
    services = "10.28.0.0/20"
  }
}

variable "gpu" {
  description = "Nodes for models that need a GPU (none of the example's do): machine type, accelerator, ceiling. Zero nodes until an InferenceService asks for nvidia.com/gpu."
  type = object({
    machine_type = string
    type         = string
    count        = number
    max_nodes    = number
  })
  default = {
    machine_type = "g2-standard-8"
    type         = "nvidia-l4"
    count        = 1
    max_nodes    = 2
  }
}

variable "serving_nodes" {
  description = "The general pool: platform add-ons (Argo CD, Knative, KServe, Prometheus) and CPU models, staging and production. Each InferenceService keeps two replicas."
  type = object({
    machine_type = string
    min_nodes    = number
    max_nodes    = number
  })
  default = {
    machine_type = "e2-standard-8"
    min_nodes    = 3
    max_nodes    = 9
  }
}
