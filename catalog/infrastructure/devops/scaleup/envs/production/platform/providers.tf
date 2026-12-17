provider "aws" {
  region = var.region

  default_tags {
    tags = {
      managed-by  = "terraform"
      stack       = "devops-scaleup"
      root        = "production/platform"
      environment = "production" # scope tag: other scopes' apply roles cannot touch it
    }
  }
}

# Authenticated by GITHUB_TOKEN: a GitHub App installation token minted in
# the workflow (README §6.2).
provider "github" {
  owner = var.app_repository.owner
}
