output "gateway_url" {
  description = "The LLM gateway: must equal the GATEWAY_URL variable the bootstrap wrote."
  value       = module.environment.gateway_url
}

output "search_endpoint" {
  description = "Azure AI Search endpoint."
  value       = module.environment.search_endpoint
}

output "app_fqdn" {
  description = "The assistant's address, resolvable inside the network only."
  value       = module.environment.app_fqdn
}

output "app_private_ip" {
  description = "The internal environment's private address."
  value       = module.environment.app_private_ip
}

output "gateway_public_network_access" {
  description = "Must be false after the first apply (README §6.4)."
  value       = module.environment.gateway_public_network_access
}

output "deployments" {
  description = "Deployment name → model and version."
  value       = module.environment.deployments
}
