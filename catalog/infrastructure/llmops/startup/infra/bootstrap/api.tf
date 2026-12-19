# The assistant's API as an Entra ID application. Container Apps' built-in
# authentication (infra/auth.tf) accepts only access tokens issued for this
# application, and Entra ID issues them only to clients that were assigned
# its app role. Creating applications needs Entra ID rights that tf-apply
# does not have, which is why this lives in the bootstrap.

locals {
  # A stable GUID for the app role, derived from the repository: the same on
  # every apply, different for every repository.
  ask_role_id = uuidv5("url", "https://github.com/${local.repo.owner}/${local.repo.name}#Assistant.Ask")
}

resource "azuread_application" "api" {
  display_name     = "${var.name} API"
  description      = "The Ledgerly assistant's API (Container Apps). Callers need the Assistant.Ask app role."
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azurerm_client_config.current.object_id]

  api {
    # v2 tokens, whose issuer is https://login.microsoftonline.com/<tenant>/v2.0,
    # the issuer the container app is configured with.
    requested_access_token_version = 2
  }

  app_role {
    id                   = local.ask_role_id
    value                = "Assistant.Ask"
    display_name         = "Ask the assistant"
    description          = "Call POST /ask on the assistant's API."
    allowed_member_types = ["Application"]
    enabled              = true
  }

  # The identifier URI is managed by azuread_application_identifier_uri,
  # because it contains this application's own client ID.
  lifecycle {
    ignore_changes = [identifier_uris]
  }
}

resource "azuread_application_identifier_uri" "api" {
  application_id = azuread_application.api.id
  identifier_uri = "api://${azuread_application.api.client_id}"
}

resource "azuread_service_principal" "api" {
  client_id = azuread_application.api.client_id
  owners    = [data.azurerm_client_config.current.object_id]

  # Entra ID refuses a token for this API to any client that was not
  # assigned a role: the first line of defence, before the container app
  # checks its own list of allowed clients.
  app_role_assignment_required = true
}

resource "azuread_app_role_assignment" "eval" {
  app_role_id         = local.ask_role_id
  principal_object_id = azurerm_user_assigned_identity.ci["eval"].principal_id
  resource_object_id  = azuread_service_principal.api.object_id
}
