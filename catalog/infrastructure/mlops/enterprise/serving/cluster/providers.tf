provider "google" {
  project = var.projects.serving.id
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-enterprise"
    root       = "serving-cluster"
  }
}
