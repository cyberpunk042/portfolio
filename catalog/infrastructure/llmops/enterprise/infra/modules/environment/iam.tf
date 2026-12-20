# Every role assignment in the environment. tf-apply may create only these
# roles (the condition set in the bootstrap): adding a new one means adding
# its GUID to the bootstrap's grantable_role_ids first.
#
# Who can reach the models:
#   the gateway's identity   Cognitive Services OpenAI User on Foundry, and
#                            Cognitive Services User on Content Safety
#   the app (runtime)        nothing on Foundry: through the gateway only
#   the CI identity          Foundry User on the project, for the safety
#                            evaluators. That role carries data actions on
#                            Microsoft.CognitiveServices/*, so treat the CI
#                            identity as able to call the deployments
#                            directly, outside the gateway's limits. The
#                            pipeline's own token ceilings bound it, and it
#                            is usable only from the evaluation environments
#                            (README §8).

# --- the gateway -------------------------------------------------------------
resource "azurerm_role_assignment" "gateway_openai" {
  scope                = azurerm_cognitive_account.foundry.id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = azurerm_api_management.this.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Content Safety's data plane, for the gateway's screening calls. Nothing
# else has a role on it.
resource "azurerm_role_assignment" "gateway_content_safety" {
  scope                = azurerm_cognitive_account.content_safety.id
  role_definition_name = "Cognitive Services User"
  principal_id         = azurerm_api_management.this.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "gateway_metrics" {
  scope                = azurerm_application_insights.this.id
  role_definition_name = "Monitoring Metrics Publisher"
  principal_id         = azurerm_api_management.this.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# --- the app: read the indexes ----------------------------------------------
resource "azurerm_role_assignment" "runtime_search" {
  scope                = azurerm_search_service.this.id
  role_definition_name = "Search Index Data Reader"
  principal_id         = var.shared.identities.runtime.principal_id
  principal_type       = "ServicePrincipal"
}

# --- CI: build and score indexes, evaluate, read traces ---------------------
locals {
  ci_roles = {
    search_service = { scope = azurerm_search_service.this.id, role = "Search Service Contributor" }
    search_data    = { scope = azurerm_search_service.this.id, role = "Search Index Data Contributor" }
    project        = { scope = azurerm_cognitive_account_project.this.id, role = "Foundry User" }
    app_reader     = { scope = azurerm_container_app.assistant.id, role = "Reader" }
    workspace      = { scope = azurerm_log_analytics_workspace.this.id, role = "Log Analytics Reader" } # also lets `az monitor log-analytics workspace show` read the workspace ID
  }
}

resource "azurerm_role_assignment" "ci" {
  for_each = local.ci_roles

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = var.shared.identities.ci.principal_id
  principal_type       = "ServicePrincipal"
}

# --- deploy: new revisions and traffic on this one app ----------------------
resource "azurerm_role_assignment" "deploy_app" {
  scope                = azurerm_container_app.assistant.id
  role_definition_name = "Container Apps Contributor"
  principal_id         = var.shared.identities.deploy.principal_id
  principal_type       = "ServicePrincipal"
}

# The Azure CLI reads the environment while it updates the app; Reader on
# the group covers those reads and grants no change.
resource "azurerm_role_assignment" "deploy_reader" {
  scope                = data.azurerm_resource_group.this.id
  role_definition_name = "Reader"
  principal_id         = var.shared.identities.deploy.principal_id
  principal_type       = "ServicePrincipal"
}
