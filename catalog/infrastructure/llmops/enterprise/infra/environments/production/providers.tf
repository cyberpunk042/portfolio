# The production subscription: everything this root creates.
provider "azurerm" {
  subscription_id = var.subscription_id

  # The bootstrap registers resource providers; this identity has no
  # subscription-level rights and must not try.
  resource_provider_registrations = "none"

  features {
    cognitive_account {
      # A deleted Foundry resource is kept (soft-deleted) by Azure; purging
      # it would also purge its deployments' history.
      purge_soft_delete_on_destroy = false
    }
    api_management {
      # Same for a deleted gateway: recoverable for 48 hours.
      purge_soft_delete_on_destroy = false
    }
  }
}

# The shared subscription, read only: the identities and the registry the
# bootstrap created (tf-apply-production has Reader on that group).
provider "azurerm" {
  alias           = "shared"
  subscription_id = var.shared_subscription_id

  resource_provider_registrations = "none"

  features {}
}

provider "azapi" {
  subscription_id = var.subscription_id
}
