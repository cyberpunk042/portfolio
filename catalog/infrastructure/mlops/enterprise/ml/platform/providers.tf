provider "google" {
  project = var.projects.ml.id
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-enterprise"
    root       = "ml-platform"
  }
}
