output "resource_group_ids" {
  description = "The environment group (tf-apply manages it) and the network group (administrators only)."
  value = {
    environment = azurerm_resource_group.environment.id
    network     = azurerm_resource_group.network.id
  }
}

output "subnet_ids" {
  description = "Subnet IDs by role: apps, runners, endpoints, gateway."
  value       = { for k, s in azurerm_subnet.this : k => s.id }
}

output "private_dns_zone_ids" {
  description = "Private DNS zone IDs by service."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}

output "runner_network_settings_id" {
  description = "The GitHubId to give GitHub when you create the hosted network configuration (README §6.3)."
  value       = azapi_resource.runner_network_settings.output.tags.GitHubId
}

output "runner_egress_ip" {
  description = "The one public address the runners reach the internet from."
  value       = azurerm_public_ip.runners.ip_address
}

output "policy_assignments" {
  description = "The Deny policies assigned to this subscription."
  value       = { for k, a in azurerm_subscription_policy_assignment.deny : k => a.policy_definition_id }
}
