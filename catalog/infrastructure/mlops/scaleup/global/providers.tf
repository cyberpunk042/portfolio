provider "google" {
  project = var.projects.shared.id
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-scaleup"
    root       = "global"
  }
}

# Authenticated by GITHUB_TOKEN: a GitHub App installation token minted in
# the workflow, limited to the ML repository (README §6.2).
provider "github" {
  owner = var.ml_repository.owner
}
