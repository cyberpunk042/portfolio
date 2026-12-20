# Who read or changed the Terraform state. The state holds every resource's
# attributes, some of them sensitive, so each read, write and delete on its
# blobs is logged: caller identity, operation, blob, time and result.
#
# Azure Monitor resource logs, which Microsoft recommends over the classic
# Storage Analytics logs and which need no account key (keys are off on this
# account). They go to a workspace of their own in the state resource group,
# where only administrators have write rights: the identities that read and
# write the state can neither change this setting nor delete the logs.
resource "azurerm_log_analytics_workspace" "state_audit" {
  name                = module.names.state_workspace
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
  sku                 = "PerGB2018"
  retention_in_days   = var.state_log_retention_days

  # Queries and ingestion with Entra ID only, no shared key.
  local_authentication_enabled = false

  tags = var.tags

  depends_on = [azurerm_resource_provider_registration.this]
}

# Table StorageBlobLogs. The categories are those of the blob service
# (Microsoft.Storage/storageAccounts/blobServices); the diagnostic setting
# targets that service, not the account.
resource "azurerm_monitor_diagnostic_setting" "state_blobs" {
  name                       = "state-access-to-workspace"
  target_resource_id         = "${azurerm_storage_account.state.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.state_audit.id

  enabled_log {
    category = "StorageRead"
  }

  enabled_log {
    category = "StorageWrite"
  }

  enabled_log {
    category = "StorageDelete"
  }

  depends_on = [azurerm_resource_provider_registration.this]
}

# The audit trail outlives a mistaken destroy, like the state itself.
resource "azurerm_management_lock" "state_audit" {
  name       = "terraform-state-audit"
  scope      = azurerm_log_analytics_workspace.state_audit.id
  lock_level = "CanNotDelete"
  notes      = "Holds the access logs of the Terraform state. Remove deliberately, never as part of an apply."
}
