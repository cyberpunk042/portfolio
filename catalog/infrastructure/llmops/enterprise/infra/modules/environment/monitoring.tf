# One workspace per environment for everything written:
#   - the container app's console (table ContainerAppConsoleLogs, through
#     the diagnostic setting in app.tf): one JSON line per answer (prompt,
#     index, tokens, latency) and, for a sampled share, a redacted trace that
#     the trace evaluation reads (pipeline README §3.6);
#   - Application Insights: the gateway's token metrics per caller.
resource "azurerm_log_analytics_workspace" "this" {
  name                = local.n.logs
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days

  # Queries and ingestion with Entra ID only, no shared key.
  local_authentication_enabled = false

  tags = local.tags
}

resource "azurerm_application_insights" "this" {
  name                = local.n.insights
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  workspace_id        = azurerm_log_analytics_workspace.this.id
  application_type    = "other"

  # Telemetry is accepted only with an Entra ID token (the gateway's
  # identity, Monitoring Metrics Publisher), never with the connection
  # string alone.
  local_authentication_enabled = false

  tags = local.tags
}
