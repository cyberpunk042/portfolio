# Applied from a workstation by an administrator of the four projects, with
# Application Default Credentials (`gcloud auth application-default login`).
# Every resource names its project; the default is the security project,
# where the keys, the state, the pool and the Terraform identities live.
provider "google" {
  project = var.projects.security
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-enterprise"
    root       = "bootstrap"
  }
}

provider "google-beta" {
  project = var.projects.security
  region  = var.region
}

# The administrator's own token (GITHUB_TOKEN, e.g. `gh auth token`): the
# gates that decide who gets an apply identity are not something those
# identities may change.
provider "github" {
  owner = var.infra_repository.owner
}
