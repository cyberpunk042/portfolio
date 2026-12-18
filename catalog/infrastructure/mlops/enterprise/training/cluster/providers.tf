provider "google" {
  project = var.projects.training.id
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-enterprise"
    root       = "training-cluster"
  }
}
