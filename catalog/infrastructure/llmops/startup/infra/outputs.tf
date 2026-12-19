output "assistant_url" {
  description = "The assistant's public address (Entra ID authentication on every path but /healthz)."
  value       = "https://${azurerm_container_app.assistant.ingress[0].fqdn}"
}

# The pipeline example's repository variables, under these exact names
# (pipeline README §5). Identifiers, not secrets. With the bootstrap's
# github_variables, this is the complete list.
output "github_variables" {
  description = "Repository variables for the pipeline example's workflow."
  value = {
    AZURE_OPENAI_ENDPOINT        = "https://${local.subdomain}.openai.azure.com/"
    AZURE_AI_PROJECT_ENDPOINT    = "https://${local.subdomain}.services.ai.azure.com/api/projects/${azurerm_cognitive_account_project.this.name}"
    CHAT_DEPLOYMENT              = azurerm_cognitive_deployment.this["chat"].name
    JUDGE_DEPLOYMENT             = azurerm_cognitive_deployment.this["judge"].name
    JUDGE_IS_REASONING_MODEL     = tostring(var.models.judge.reasoning)
    CONTAINER_APP_NAME           = azurerm_container_app.assistant.name
    CONTAINER_APP_DEFAULT_DOMAIN = azurerm_container_app_environment.this.default_domain
    ACR_LOGIN_SERVER             = azurerm_container_registry.this.login_server
  }
}
