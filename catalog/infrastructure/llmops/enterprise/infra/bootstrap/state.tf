# The Terraform state, in the shared subscription: one storage account, one
# container per root.
#
#   tfstate             this bootstrap; administrators only
#   tfstate-staging     the staging root; tf-apply-staging writes it
#   tfstate-production  the production root; tf-apply-production writes it
#
# A container per root means a role per container: the staging identity
# cannot read or overwrite production's state.
#
# The state group, account and bootstrap container are created by hand once
# (README §6.1), because Terraform needs them before it can run; these import
# blocks adopt them on the first apply, after which Terraform enforces the
# settings below.
import {
  to = azurerm_resource_group.state
  id = "/subscriptions/${var.subscription_ids.shared}/resourceGroups/${module.names.state_resource_group}"
}

import {
  to = azurerm_storage_account.state
  id = "/subscriptions/${var.subscription_ids.shared}/resourceGroups/${module.names.state_resource_group}/providers/Microsoft.Storage/storageAccounts/${var.state_storage_account}"
}

import {
  to = azurerm_storage_container.bootstrap
  id = "/subscriptions/${var.subscription_ids.shared}/resourceGroups/${module.names.state_resource_group}/providers/Microsoft.Storage/storageAccounts/${var.state_storage_account}/blobServices/default/containers/tfstate"
}

resource "azurerm_resource_group" "state" {
  name     = module.names.state_resource_group
  location = var.location
  tags     = var.tags
}

# Accepted findings (README §8, design deviations):
# - AZU-0012, no network rules: public network access stays on, with Entra
#   ID as the only way in (shared keys and SAS are off; every request needs
#   a data role on its container). Unlike every service of the
#   environments, the state is not behind a private endpoint: the bootstrap
#   is applied from an administrator's machine, and the environment roots
#   are planned and applied on standard GitHub-hosted runners, because
#   Terraform only talks to Azure Resource Manager and to this account.
#   Moving the state behind a private endpoint means running those jobs on
#   the private runner groups and giving administrators a way into a
#   network; README §9.
# - AZU-0060, customer-managed keys: the state is encrypted with Microsoft-
#   managed keys (AES-256), twice (infrastructure encryption below). A
#   customer-managed key adds a Key Vault to run, and a deleted or disabled
#   key makes the state unreadable. This stack has no secret to keep, so no
#   Key Vault; README §9.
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

resource "azurerm_storage_container" "bootstrap" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "environment" {
  for_each = local.environments

  name                  = "tfstate-${each.key}"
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
  notes      = "Holds the Terraform state of every root. Remove deliberately, never as part of an apply."
}
