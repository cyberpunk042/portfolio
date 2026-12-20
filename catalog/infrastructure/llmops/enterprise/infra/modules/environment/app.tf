# The assistant runs in an internal Container Apps environment: it has no
# public address at all. Its load balancer has a private address in
# snet-apps, and Azure accepts only "Disabled" for public network access on
# such an environment. Workload profiles (the Consumption profile here) are
# what lets an environment use a subnet of your own network.
#
# Logs go through Azure Monitor (a diagnostic setting), not the legacy
# "log-analytics" destination: that one writes with the workspace's shared
# key through the HTTP Data Collector API, which this workspace refuses
# (local authentication off) and whose support ended on 14 September 2026.
# The tables are the resource-specific ContainerAppConsoleLogs and
# ContainerAppSystemLogs, which the trace evaluation queries.
resource "azurerm_container_app_environment" "this" {
  name                = local.n.cae
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  logs_destination    = "azure-monitor"

  infrastructure_subnet_id       = data.azurerm_subnet.this["apps"].id
  internal_load_balancer_enabled = true
  public_network_access          = "Disabled"

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  tags = local.tags
}

# The environment's generated domain, resolved inside the network: every
# app and every revision label is a name under it (the candidate's address
# included), so one wildcard record covers them all.
resource "azurerm_private_dns_zone" "apps" {
  name                = azurerm_container_app_environment.this.default_domain
  resource_group_name = data.azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_private_dns_a_record" "apps" {
  for_each = toset(["*", "@"])

  name                = each.value
  private_dns_zone_id = azurerm_private_dns_zone.apps.id
  ttl                 = 300
  records             = [azurerm_container_app_environment.this.static_ip_address]
}

resource "azurerm_private_dns_zone_virtual_network_link" "apps" {
  name                = local.n.vnet
  private_dns_zone_id = azurerm_private_dns_zone.apps.id
  virtual_network_id  = data.azurerm_virtual_network.this.id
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
  name                         = local.n.app
  resource_group_name          = data.azurerm_resource_group.this.name
  container_app_environment_id = azurerm_container_app_environment.this.id

  # Multiple: a release starts with no traffic and is evaluated on its own
  # label address before it is promoted; the previous revision stays active
  # for a rollback (pipeline README §3.4–3.5).
  revision_mode          = "Multiple"
  max_inactive_revisions = 10

  identity {
    type         = "UserAssigned"
    identity_ids = [var.shared.identities.runtime.id]
  }

  registry {
    server   = var.shared.registry_login_server
    identity = var.shared.identities.runtime.id
  }

  # "External" to the environment, which is internal: the app is reachable
  # from the whole network (the runners, for the canary and the red team),
  # never from the internet.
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
    min_replicas = var.replicas.min
    max_replicas = var.replicas.max

    http_scale_rule {
      name                = "http"
      concurrent_requests = "20"
    }

    container {
      name   = "assistant"
      image  = var.placeholder_image
      cpu    = 0.5
      memory = "1Gi"

      # The first revision's settings. Every release replaces them as a
      # whole (release_candidate.sh, --replace-env-vars), because the index
      # a revision reads is part of the release: SEARCH_INDEX moves with the
      # image, and a rollback restores both.
      env {
        name  = "AZURE_CLIENT_ID"
        value = var.shared.identities.runtime.client_id
      }
      env {
        name  = "AZURE_TOKEN_CREDENTIALS"
        value = "ManagedIdentityCredential"
      }
      env {
        name  = "GATEWAY_URL"
        value = local.n.gateway_url
      }
      env {
        name  = "SEARCH_ENDPOINT"
        value = local.n.search_endpoint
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

  # The release script owns what a release changes: the image, the settings
  # (the index among them), the revision name and the traffic. Terraform owns
  # everything else and must not undo a release (README §3.8).
  lifecycle {
    ignore_changes = [
      template[0].container[0].image,
      template[0].container[0].env,
      template[0].revision_suffix,
      ingress[0].traffic_weight,
    ]
  }

  # The image is pulled with the runtime identity, whose AcrPull is granted
  # by the bootstrap; the search and gateway roles below must exist before
  # the first real revision answers.
  depends_on = [azurerm_role_assignment.runtime_search]
}

# Container Apps' built-in authentication, with Entra ID. Every request
# except GET /healthz must carry an access token that:
#   - was issued by this tenant (v2 issuer),
#   - is for this environment's API application (audience),
#   - was obtained by an allowed client (the environment's CI identity, plus
#     var.extra_api_clients).
# Anything else gets 401 before it reaches the code. No client secret: the
# platform only validates tokens, it never requests them.
#
# azapi because azurerm has no resource for authConfigs (checked in the
# azurerm 5.16 schema). The API version is GA.
resource "azapi_resource" "auth" {
  type      = "Microsoft.App/containerApps/authConfigs@2026-07-01"
  name      = "current"
  parent_id = azurerm_container_app.assistant.id

  body = {
    properties = {
      platform = {
        enabled = true
      }
      globalValidation = {
        unauthenticatedClientAction = "Return401"
        excludedPaths               = ["/healthz"]
      }
      httpSettings = {
        requireHttps = true
      }
      identityProviders = {
        azureActiveDirectory = {
          enabled = true
          registration = {
            clientId     = var.api_client_id
            openIdIssuer = "https://login.microsoftonline.com/${var.tenant_id}/v2.0"
          }
          validation = {
            allowedAudiences = [var.api_client_id, "api://${var.api_client_id}"]
            defaultAuthorizationPolicy = {
              allowedApplications = concat(
                [var.shared.identities.ci.client_id],
                var.extra_api_clients,
              )
            }
          }
        }
      }
    }
  }
}
