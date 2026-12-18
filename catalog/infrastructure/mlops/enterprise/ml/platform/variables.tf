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
  description = "Region of every regional resource (GCP_REGION); the keys are in the same region."
  type        = string
  default     = "northamerica-northeast1"
}

variable "network" {
  description = "Address plan of the ml VPC: the subnet Cloud Run's instances get addresses from (Direct VPC egress), and the range reserved for Google-managed services (Cloud SQL's private IP)."
  type = object({
    subnet_cidr          = string
    services_range_start = string
    services_range_size  = number
  })
  default = {
    subnet_cidr          = "10.30.0.0/24"
    services_range_start = "10.31.0.0"
    services_range_size  = 20
  }
}

variable "mlflow_image" {
  description = "MLflow's official full image on GHCR (PostgreSQL driver and Cloud Storage client included), pulled through the `ghcr` remote repository. A tag for people, a digest for the machine."
  type = object({
    path   = string
    tag    = string
    digest = string
  })
  default = {
    path   = "mlflow/mlflow"
    tag    = "v3.18.2-full"
    digest = "sha256:8a1fa99ceb6270c6b967073de710ca2c6fa8a91849cd5053cfabd149071e4cd7"
  }

  validation {
    condition     = can(regex("^sha256:[0-9a-f]{64}$", var.mlflow_image.digest))
    error_message = "Pin the image by its sha256 digest."
  }
}

variable "sql_proxy_image" {
  description = "Cloud SQL Auth Proxy, run as MLflow's sidecar: Google's image, by digest."
  type        = string
  default     = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.28.3@sha256:6724206fa45cbbec64ac729745d1e30c6ab4fd881c273afa869aece35f11b239"

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.sql_proxy_image))
    error_message = "Pin the image by its sha256 digest."
  }
}

variable "mlflow_db_tier" {
  description = "Cloud SQL machine type of MLflow's database: two dedicated vCPUs, per zone of the HA pair."
  type        = string
  default     = "db-custom-2-7680"
}

variable "inference_sample_retention_days" {
  description = "Days an inference sample (one CSV per day, written by the serving cluster) is kept: the drift check reads yesterday's, audits read older ones."
  type        = number
  default     = 400

  validation {
    condition     = var.inference_sample_retention_days >= 30
    error_message = "Keep at least 30 days."
  }
}
