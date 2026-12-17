# Authenticated by GITHUB_TOKEN: an installation token minted in the
# workflow, from the read-only App for plans and from the writing App for
# applies (README §6.4), limited to the application and GitOps repositories.
provider "github" {
  owner = var.app_repository.owner
}
