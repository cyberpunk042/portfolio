# The runtime identity: calls the assistant's model deployment and pulls the
# image. Nothing else.
resource "azurerm_user_assigned_identity" "runtime" {
  name                = "id-${var.name}-runtime"
  resource_group_name = data.azurerm_resource_group.app.name
  location            = local.location
  tags                = local.tags
}

# Logs go through Azure Monitor (a diagnostic setting), not the legacy
# "log-analytics" destination: that one writes with the workspace's shared
# key through the HTTP Data Collector API, which this workspace refuses
# (local authentication off) and whose support ended on 14 September 2026.
# The tables are the resource-specific ContainerAppConsoleLogs and
# ContainerAppSystemLogs.
resource "azurerm_container_app_environment" "this" {
  name                = "cae-${var.name}"
  resource_group_name = data.azurerm_resource_group.app.name
  location            = local.location
  logs_destination    = "azure-monitor"
  tags                = local.tags
}

resource "azurerm_monitor_diagnostic_setting" "environment_logs" {
  name                           = "logs-to-workspace"
  target_resource_id             = azurerm_container_app_environment.this.id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.this.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }
}

resource "azurerm_container_app" "assistant" {
  name                         = "ca-${var.name}"
  resource_group_name          = data.azurerm_resource_group.app.name
  container_app_environment_id = azurerm_container_app_environment.this.id

  # Multiple: a release starts with no traffic and is evaluated on its own
  # label address before it is promoted; the previous revision stays ready
  # for a rollback (pipeline README §3.4–3.6).
  revision_mode          = "Multiple"
  max_inactive_revisions = 10

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.runtime.id]
  }

  registry {
    server   = azurerm_container_registry.this.login_server
    identity = azurerm_user_assigned_identity.runtime.id
  }

  ingress {
    external_enabled           = true
    target_port                = 8080
    transport                  = "auto"
    allow_insecure_connections = false

    # Only the first revision. From then on the pipeline owns the traffic
    # weights (see ignore_changes below).
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    # Scale to zero when idle: no traffic, no cost. The first request after
    # a quiet period waits for a start.
    min_replicas = 0
    max_replicas = var.max_replicas

    http_scale_rule {
      name                = "http"
      concurrent_requests = "20"
    }

    container {
      name   = "assistant"
      image  = var.placeholder_image
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.runtime.client_id
      }
      env {
        # The Azure SDK uses the managed identity and nothing else.
        name  = "AZURE_TOKEN_CREDENTIALS"
        value = "ManagedIdentityCredential"
      }
      env {
        name  = "AZURE_OPENAI_ENDPOINT"
        value = "https://${local.subdomain}.openai.azure.com/"
      }
      env {
        name  = "CHAT_DEPLOYMENT"
        value = azurerm_cognitive_deployment.this["chat"].name
      }

      readiness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }

      liveness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }
    }
  }

  tags = local.tags

  # The pipeline releases new images as new revisions and moves the traffic;
  # Terraform owns everything else and must not undo a release.
  lifecycle {
    ignore_changes = [
      template[0].container[0].image,
      template[0].revision_suffix,
      ingress[0].traffic_weight,
    ]
  }

  # The registry is pulled with the runtime identity: its role must exist
  # before the first revision starts.
  depends_on = [azurerm_role_assignment.runtime_acr_pull]
}
