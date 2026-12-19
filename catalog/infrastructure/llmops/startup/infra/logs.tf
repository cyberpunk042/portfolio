# Container logs: the service writes one JSON line per answer (prompt, model,
# tokens, latency), never the question or the answer.
resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name}"
  resource_group_name = data.azurerm_resource_group.app.name
  location            = local.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days

  # Queries and ingestion with Entra ID only, no shared key. The Container
  # Apps environment sends logs with its own platform identity.
  local_authentication_enabled = false

  tags = local.tags
}
