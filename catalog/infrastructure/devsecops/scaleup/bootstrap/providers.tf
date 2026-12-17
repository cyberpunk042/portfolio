provider "aws" {
  region = var.region

  # A wrong profile fails instead of writing these identities into another
  # account.
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      managed-by = "terraform"
      stack      = "devsecops-scaleup"
      root       = "bootstrap"
    }
  }
}

# Applied by an administrator of this repository with their own token
# (GITHUB_TOKEN, e.g. `gh auth token`): the environments and the ruleset
# decide who gets an apply role, so CI must not be able to change them.
provider "github" {
  owner = var.security_repository.owner
}
