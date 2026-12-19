provider "azurerm" {
  subscription_id = var.subscription_id

  # Providers are registered explicitly (services.tf), so that what this
  # subscription enables is reviewed like everything else.
  resource_provider_registrations = "none"

  # Data-plane calls to storage (the state container) use Entra ID, because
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
