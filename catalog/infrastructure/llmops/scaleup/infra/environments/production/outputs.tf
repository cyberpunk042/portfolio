output "gateway_url" {
  description = "The LLM gateway: must equal the GATEWAY_URL variable the bootstrap wrote."
  value       = module.environment.gateway_url
}

output "search_endpoint" {
  description = "Azure AI Search endpoint."
  value       = module.environment.search_endpoint
}

output "app_fqdn" {
  description = "The assistant's address."
  value       = module.environment.app_fqdn
}

output "deployments" {
  description = "Deployment name → model and version."
  value       = module.environment.deployments
}
