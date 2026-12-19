output "gateway_url" {
  description = "Base URL of the LLM gateway: the pipeline's GATEWAY_URL."
  value       = "${azurerm_api_management.this.gateway_url}/${azurerm_api_management_api.llm.path}"
}

output "search_endpoint" {
  description = "Azure AI Search endpoint: the pipeline's SEARCH_ENDPOINT."
  value       = "https://${azurerm_search_service.this.name}.search.windows.net"
}

output "project_endpoint" {
  description = "Foundry project endpoint: the pipeline's AZURE_AI_PROJECT_ENDPOINT."
  value       = local.n.project_endpoint
}

output "app_fqdn" {
  description = "The assistant's address (its stable, traffic-weighted one)."
  value       = azurerm_container_app.assistant.ingress[0].fqdn
}

output "deployments" {
  description = "Deployment name → model and version."
  value       = { for k, d in azurerm_cognitive_deployment.this : d.name => "${d.model[0].name} ${d.model[0].version}" }
}

output "gateway_sku" {
  description = "The gateway's tier (tests compare staging and production)."
  value       = azurerm_api_management.this.sku_name
}

output "search_replicas" {
  description = "Search replicas: 2 or more for the read SLA."
  value       = azurerm_search_service.this.replica_count
}

output "min_replicas" {
  description = "Copies of the assistant always running."
  value       = azurerm_container_app.assistant.template[0].min_replicas
}
