provider "azurerm" {
  subscription_id = var.subscription_id

  # Providers are registered explicitly (services.tf), so that what this
  # subscription enables is reviewed like everything else.
  resource_provider_registrations = "none"

  # Data-plane calls to storage (the state containers) use Entra ID, because
  # shared keys are switched off.
  storage_use_azuread = true

  features {
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

provider "azuread" {
  tenant_id = var.tenant_id
}

# The administrator's own GitHub sign-in (README §6.2): GITHUB_TOKEN from
# `gh auth token`, for an administrator of the repository. No CI job runs
# this root, so no workflow ever holds a token that can change the
# environments' reviewers.
provider "github" {
  owner = var.github_repository.owner
}
