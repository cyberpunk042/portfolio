provider "google" {
  project = var.projects.production.id
  region  = var.region

  default_labels = {
    managed-by  = "terraform"
    stack       = "mlops-scaleup"
    root        = "production"
    environment = "production"
  }
}

# Authenticated by GITHUB_TOKEN: a GitHub App installation token minted in
# the workflow, limited to the ML repository (README §6.2).
provider "github" {
  owner = var.ml_repository.owner
}
