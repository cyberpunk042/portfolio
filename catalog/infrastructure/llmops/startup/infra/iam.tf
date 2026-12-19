# Every role assignment of the application stack. tf-apply may create only
# these roles (the condition set in the bootstrap): adding a new one means
# adding its GUID to the bootstrap's grantable_role_ids first.

# --- runtime -----------------------------------------------------------------
resource "azurerm_role_assignment" "runtime_openai" {
  scope                = azurerm_cognitive_account.foundry.id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = azurerm_user_assigned_identity.runtime.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "runtime_acr_pull" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.runtime.principal_id
  principal_type       = "ServicePrincipal"
}

# --- evaluation: both deployments, and the safety evaluators ---------------
resource "azurerm_role_assignment" "eval_openai" {
  scope                = azurerm_cognitive_account.foundry.id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = data.azurerm_user_assigned_identity.ci["eval"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "eval_project" {
  scope                = azurerm_cognitive_account_project.this.id
  role_definition_name = "Foundry User"
  principal_id         = data.azurerm_user_assigned_identity.ci["eval"].principal_id
  principal_type       = "ServicePrincipal"
}

# --- deploy: push images, update this one app ------------------------------
resource "azurerm_role_assignment" "deploy_acr_push" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_user_assigned_identity.ci["deploy"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "deploy_app" {
  scope                = azurerm_container_app.assistant.id
  role_definition_name = "Container Apps Contributor"
  principal_id         = data.azurerm_user_assigned_identity.ci["deploy"].principal_id
  principal_type       = "ServicePrincipal"
}

# The Azure CLI reads the registry and the environment while it signs in to
# the registry and updates the app; Reader on the group covers those reads
# and grants no change.
resource "azurerm_role_assignment" "deploy_reader" {
  scope                = data.azurerm_resource_group.app.id
  role_definition_name = "Reader"
  principal_id         = data.azurerm_user_assigned_identity.ci["deploy"].principal_id
  principal_type       = "ServicePrincipal"
}
