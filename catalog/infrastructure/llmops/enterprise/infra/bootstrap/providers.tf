# The shared subscription: state, identities, registry.
provider "azurerm" {
  subscription_id = var.subscription_ids.shared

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

# Each environment's subscription: its landing zone (modules/landing-zone).
provider "azurerm" {
  alias           = "staging"
  subscription_id = var.subscription_ids.staging

  resource_provider_registrations = "none"

  features {
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

provider "azurerm" {
  alias           = "production"
  subscription_id = var.subscription_ids.production

  resource_provider_registrations = "none"

  features {
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

# azapi addresses resources by their full ID, subscription included: one
# provider serves all three subscriptions.
provider "azapi" {
  subscription_id = var.subscription_ids.shared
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
