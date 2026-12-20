output "resource_groups" {
  description = "The four resource groups: state and shared (this root), staging and production (their roots)."
  value = merge(
    { state = azurerm_resource_group.state.name, shared = azurerm_resource_group.shared.name },
    { for env in local.environments : env => azurerm_resource_group.environment[env].name },
  )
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
      identity  = azurerm_user_assigned_identity.ci[ge.identity].name
      branch    = coalesce(ge.branch, "any")
      reviewers = ge.reviewers
    }
  }
}
