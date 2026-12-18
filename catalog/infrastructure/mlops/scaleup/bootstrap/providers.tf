# Applied once, from a workstation, by an administrator of the three projects
# using Application Default Credentials (`gcloud auth application-default
# login`). Resources name their project explicitly; the default is the shared
# project, where the pool, the state and the CI identities live.
provider "google" {
  project = var.projects.shared
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-scaleup"
    root       = "bootstrap"
  }
}

provider "google-beta" {
  project = var.projects.shared
  region  = var.region
}

# The administrator's own token (GITHUB_TOKEN, e.g. `gh auth token`): the
# gates that decide who gets an apply identity are not something those
# identities may change.
provider "github" {
  owner = var.infra_repository.owner
}
