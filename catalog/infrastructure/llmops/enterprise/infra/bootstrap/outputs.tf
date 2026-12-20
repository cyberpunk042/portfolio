output "resource_groups" {
  description = "The resource groups: state and shared (shared subscription); each environment's group and network group (its own subscription)."
  value = merge(
    { state = azurerm_resource_group.state.id, shared = azurerm_resource_group.shared.id },
    { for env, lz in local.landing_zones : env => lz.resource_group_ids.environment },
    { for env, lz in local.landing_zones : "${env}-network" => lz.resource_group_ids.network },
  )
}

output "runner_network_settings_ids" {
  description = "Per environment, the GitHubId to give GitHub when you create its hosted network configuration (README §6.3)."
  value       = { for env, lz in local.landing_zones : env => lz.runner_network_settings_id }
}

output "runner_egress_ips" {
  description = "Per environment, the one public address its runners reach the internet from."
  value       = { for env, lz in local.landing_zones : env => lz.runner_egress_ip }
}

output "api_client_ids" {
  description = "Client ID of each environment's API application."
  value       = { for env in local.environments : env => azuread_application.api[env].client_id }
}

output "federated_subjects" {
  description = "The one subject each identity trusts: compare with a failing run's `sub` claim."
  value       = { for key, credential in azurerm_federated_identity_credential.github : key => credential.subject }
}

output "registry_login_server" {
  description = "The registry both environments pull from."
  value       = azurerm_container_registry.this.login_server
}

output "github_environments" {
  description = "Each GitHub environment, the identity it unlocks and its branch rule."
  value = {
    for name, ge in local.github_environments : name => {
      identity  = ge.identity == null ? "none" : azurerm_user_assigned_identity.ci[ge.identity].name
      branch    = coalesce(ge.branch, "any")
      reviewers = coalesce(ge.reviewers, "none")
    }
  }
}
