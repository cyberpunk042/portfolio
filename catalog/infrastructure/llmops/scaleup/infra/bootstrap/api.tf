# The assistant's API, one Entra ID application per environment. Container
# Apps' built-in authentication (modules/environment/auth.tf) accepts only
# access tokens issued for its environment's application, and Entra ID issues
# them only to clients assigned the application's role. Creating
# applications needs Entra ID rights the tf-apply identities do not have,
# which is why this lives in the bootstrap.
#
# One application per environment, not one shared: a token obtained for
# staging is refused by production, and the reverse.

locals {
  # A stable GUID per environment, derived from the repository: the same on
  # every apply, different for every repository and environment.
  ask_role_id = {
    for env in local.environments :
    env => uuidv5("url", "https://github.com/${local.repo.owner}/${local.repo.name}#${env}/Assistant.Ask")
  }
}

resource "azuread_application" "api" {
  for_each = local.environments

  display_name     = "${var.name} API (${each.key})"
  description      = "The Ledgerly assistant's API in ${each.key} (Container Apps). Callers need the Assistant.Ask app role."
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azurerm_client_config.current.object_id]

  api {
    # v2 tokens, whose issuer is https://login.microsoftonline.com/<tenant>/v2.0,
    # the issuer the container app is configured with.
    requested_access_token_version = 2
  }

  app_role {
    id                   = local.ask_role_id[each.key]
    value                = "Assistant.Ask"
    display_name         = "Ask the assistant"
    description          = "Call POST /ask on the assistant's API in ${each.key}."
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
  for_each = local.environments

  application_id = azuread_application.api[each.key].id
  identifier_uri = "api://${azuread_application.api[each.key].client_id}"
}

resource "azuread_service_principal" "api" {
  for_each = local.environments

  client_id = azuread_application.api[each.key].client_id
  owners    = [data.azurerm_client_config.current.object_id]

  # Entra ID refuses a token for this API to any client that was not
  # assigned a role: the first line of defence, before the container app
  # checks its own list of allowed clients.
  app_role_assignment_required = true
}

# The environment's CI identity runs the smoke test and the canary
# evaluation against the candidate revision.
resource "azuread_app_role_assignment" "ci" {
  for_each = local.environments

  app_role_id         = local.ask_role_id[each.key]
  principal_object_id = azurerm_user_assigned_identity.ci["ci-${each.key}"].principal_id
  resource_object_id  = azuread_service_principal.api[each.key].object_id
}
