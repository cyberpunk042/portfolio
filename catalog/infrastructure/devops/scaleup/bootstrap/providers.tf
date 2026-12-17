provider "aws" {
  region = var.region

  default_tags {
    tags = {
      managed-by = "terraform"
      stack      = "devops-scaleup"
      root       = "bootstrap"
    }
  }
}

# Applied by an administrator with their own token (GITHUB_TOKEN, e.g.
# `gh auth token`): the gates that protect the Terraform roles are not
# something those roles may change.
provider "github" {
  owner = var.infra_repository.owner
}
