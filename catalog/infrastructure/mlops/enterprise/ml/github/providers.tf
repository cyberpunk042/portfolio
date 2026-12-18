# Authenticated by GITHUB_TOKEN: a GitHub App installation token minted in
# the workflow, read-only on pull requests and writing only behind the
# infra-ml environment (README §6.2). The App is installed on the ML
# repository, with the organisation permission to manage runner groups.
provider "github" {
  owner = var.ml_repository.owner
}
