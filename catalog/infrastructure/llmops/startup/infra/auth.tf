# Container Apps' built-in authentication, with Entra ID. Every request
# except GET /healthz must carry an access token that:
#   - was issued by this tenant (v2 issuer),
#   - is for the assistant's API application (audience),
#   - was obtained by an allowed client application (the evaluation identity,
#     plus var.extra_allowed_clients).
# Anything else gets 401 before it reaches the code. No client secret is
# configured: the platform only validates tokens, it never requests them.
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
                [data.azurerm_user_assigned_identity.ci["eval"].client_id],
                var.extra_allowed_clients,
              )
            }
          }
        }
      }
    }
  }
}
