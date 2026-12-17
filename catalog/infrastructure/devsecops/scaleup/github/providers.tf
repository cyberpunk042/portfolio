# Authenticated by GITHUB_TOKEN, a token of one of the two GitHub Apps
# installed on the application repository only (README §6.2): the read-only
# App for plans, the writing App for applies behind infra-github.
provider "github" {
  owner = var.app_repository.owner
}
