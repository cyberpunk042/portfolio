variable "projects" {
  description = "GCP_PROJECTS from bootstrap/: ID and number of the shared, staging and production projects."
  type = object({
    shared     = object({ id = string, number = string })
    staging    = object({ id = string, number = string })
    production = object({ id = string, number = string })
  })
}

variable "region" {
  description = "Region of every regional resource (GCP_REGION)."
  type        = string
  default     = "northamerica-northeast1"
}

variable "ml_repository" {
  description = "ML_REPOSITORY from bootstrap/: the repository whose variables and ruleset this root manages."
  type = object({
    owner    = string
    name     = string
    owner_id = number
    id       = number
  })
}

variable "workload_identity_provider" {
  description = "GCP_WIF_PROVIDER from bootstrap/; published to the ML repository as the same variable."
  type        = string

  validation {
    condition     = can(regex("^projects/[0-9]+/locations/global/workloadIdentityPools/[^/]+/providers/[^/]+$", var.workload_identity_provider))
    error_message = "Use the provider's full resource name, starting with projects/<project number>/."
  }
}

variable "registry_id" {
  description = "Artifact Registry repository for the serving images (GAR_REPOSITORY)."
  type        = string
  default     = "models"
}

variable "dvc_bucket" {
  description = "Bucket of the DVC remote (globally unique). Defaults to <shared project>-dvc."
  type        = string
  default     = null
}

variable "dvc_prefix" {
  description = "Path of this model's DVC cache inside the bucket: DVC_REMOTE_URL is gs://<bucket>/<prefix>."
  type        = string
  default     = "churn"
}

variable "mlflow_artifacts_bucket" {
  description = "Bucket of MLflow's artifacts and registered models (globally unique). Defaults to <shared project>-mlflow."
  type        = string
  default     = null
}

variable "mlflow_image" {
  description = "MLflow's official full image on GHCR (database drivers and Cloud Storage client included), pulled through the `ghcr` remote repository. A tag for people, a digest for the machine."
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

variable "mlflow_db_tier" {
  description = "Cloud SQL machine type of MLflow's database. One dedicated vCPU: tracking and registry traffic from CI is light, but shared-core tiers have no SLA."
  type        = string
  default     = "db-custom-1-3840"
}

variable "mlflow_db_password_version" {
  description = "Increment to rotate MLflow's database password: a new random value is written, once, to the database user and to Secret Manager. Neither the value nor any trace of it reaches the plan or the state."
  type        = number
  default     = 1

  validation {
    condition     = var.mlflow_db_password_version >= 1 && floor(var.mlflow_db_password_version) == var.mlflow_db_password_version
    error_message = "Use a positive whole number, and only ever increase it."
  }
}

variable "required_checks" {
  description = "Checks the ML repository's main ruleset requires: the pipeline's job names (ml-ci.yml)."
  type        = list(string)
  default     = ["Lint & tests", "Reproduce & compare with champion"]
}
