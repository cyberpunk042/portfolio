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
  description = "The assistant's address (its stable, traffic-weighted one), resolvable inside the network only."
  value       = azurerm_container_app.assistant.ingress[0].fqdn
}

output "app_private_ip" {
  description = "The internal environment's load balancer address in snet-apps."
  value       = azurerm_container_app_environment.this.static_ip_address
}

output "content_safety_endpoint" {
  description = "The Content Safety endpoint the gateway calls (privately)."
  value       = local.n.content_safety_endpoint
}

output "private_endpoints" {
  description = "Service → its private endpoint's ID."
  value       = { for k, e in azurerm_private_endpoint.this : k => e.id }
}

output "gateway_public_network_access" {
  description = "Whether the gateway's public endpoint still answers (true only during the first apply, README §6.4)."
  value       = azurerm_api_management.this.public_network_access_enabled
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
