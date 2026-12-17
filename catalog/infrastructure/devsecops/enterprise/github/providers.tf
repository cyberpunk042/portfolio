# Authenticated by GITHUB_TOKEN, a token of one of the two GitHub Apps
# installed on the organisation (README §6.2): the read-only App for plans,
# the App with organisation administration for applies behind infra-github.
provider "github" {
  owner = var.github_organization
}
