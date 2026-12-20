# Two resource groups:
#   state  the Terraform state and the CI identities; only administrators
#          change it, so tf-apply can neither delete its own state nor widen
#          its own trust
#   app    everything the assistant runs on; tf-apply manages it
#
# The state group, account and container are created by hand once (README
# §6.1), because Terraform needs them before it can run; these import blocks
# adopt them on the first apply, after which Terraform enforces the settings
# below.
import {
  to = azurerm_resource_group.state
  id = "/subscriptions/${var.subscription_id}/resourceGroups/rg-${var.name}-tfstate"
}

import {
  to = azurerm_storage_account.state
  id = "/subscriptions/${var.subscription_id}/resourceGroups/rg-${var.name}-tfstate/providers/Microsoft.Storage/storageAccounts/${var.state_storage_account}"
}

import {
  to = azurerm_storage_container.state
  id = "/subscriptions/${var.subscription_id}/resourceGroups/rg-${var.name}-tfstate/providers/Microsoft.Storage/storageAccounts/${var.state_storage_account}/blobServices/default/containers/tfstate"
}

resource "azurerm_resource_group" "state" {
  name     = "rg-${var.name}-tfstate"
  location = var.location
  tags     = var.tags
}

resource "azurerm_resource_group" "app" {
  name     = "rg-${var.name}"
  location = var.location
  tags     = var.tags
}

# Accepted findings:
# - AZU-0012, no network rules: public network access is on, because
#   GitHub-hosted runners have no fixed addresses. Every request needs an
#   Entra ID token with a data role on the container (shared keys and SAS are
#   off). Private endpoints and private runners are the Enterprise tier.
# - AZU-0060, customer-managed keys: the state is encrypted with Microsoft-
#   managed keys (AES-256), twice (infrastructure encryption below). A
#   customer-managed key adds a Key Vault to run, and a deleted or disabled
#   key makes the state unreadable. The Enterprise tier uses one.
# - AZU-0057, Storage Analytics logging: every read, write and delete on
#   the state's blobs is logged, through an Azure Monitor diagnostic setting
#   (audit.tf). The rule only recognises the classic Storage Analytics
#   settings, which azurerm offers for queues and tables only, two services
#   this account does not use. Microsoft recommends the Azure Monitor logs.
#trivy:ignore:AZU-0012
#trivy:ignore:AZU-0060
#trivy:ignore:AZU-0057
resource "azurerm_storage_account" "state" {
  name                = var.state_storage_account
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
  account_tier        = "Standard"
  # Zone- and geo-redundant: the state survives a zone and a region outage.
  account_replication_type = "GZRS"
  account_kind             = "StorageV2"

  # Entra ID only: no account key, no SAS, no anonymous access.
  shared_access_key_enabled        = false
  default_to_oauth_authentication  = true
  allow_nested_items_to_be_public  = false
  local_user_enabled               = false
  sftp_enabled                     = false
  cross_tenant_replication_enabled = false
  https_traffic_only_enabled       = true
  min_tls_version                  = "TLS1_2"
  # A second layer of encryption at the infrastructure level. Fixed at
  # creation: the README §6.1 command creates the account with it.
  infrastructure_encryption_enabled = true
  public_network_access             = "Enabled"

  blob_properties {
    # Every state write keeps the previous version: a bad apply can be rolled
    # back by restoring it.
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# Losing the state loses track of every resource: Azure refuses to delete the
# account while this lock exists, whoever asks.
resource "azurerm_management_lock" "state" {
  name       = "terraform-state"
  scope      = azurerm_storage_account.state.id
  lock_level = "CanNotDelete"
  notes      = "Holds the Terraform state of the assistant. Remove deliberately, never as part of an apply."
}
