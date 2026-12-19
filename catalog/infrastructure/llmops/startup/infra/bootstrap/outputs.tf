output "resource_group" {
  description = "The application's resource group, managed by the application stack."
  value       = azurerm_resource_group.app.name
}

output "api_client_id" {
  description = "Client ID of the assistant's API application."
  value       = azuread_application.api.client_id
}

output "federated_subjects" {
  description = "Every subject trusted, by identity and context: compare with a failing run's `sub` claim."
  value       = { for key, credential in local.credentials : key => credential.subject }
}

# The repository variables both workflows read, under these exact names
# (README §6.3). Identifiers, not secrets.
output "github_variables" {
  description = "Repository variables for .github/workflows/terraform.yml and the pipeline example."
  value = {
    AZURE_TENANT_ID          = var.tenant_id
    AZURE_SUBSCRIPTION_ID    = var.subscription_id
    AZURE_TF_PLAN_CLIENT_ID  = azurerm_user_assigned_identity.ci["tf-plan"].client_id
    AZURE_TF_APPLY_CLIENT_ID = azurerm_user_assigned_identity.ci["tf-apply"].client_id
    AZURE_EVAL_CLIENT_ID     = azurerm_user_assigned_identity.ci["eval"].client_id
    AZURE_DEPLOY_CLIENT_ID   = azurerm_user_assigned_identity.ci["deploy"].client_id
    AZURE_LOCATION           = var.location
    AZURE_RESOURCE_GROUP     = azurerm_resource_group.app.name
    AZURE_NAME               = var.name
    API_CLIENT_ID            = azuread_application.api.client_id
    API_SCOPE                = "api://${azuread_application.api.client_id}/.default"
    TF_STATE_STORAGE         = azurerm_storage_account.state.name
  }
}
