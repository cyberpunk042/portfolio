# One registry for both environments: staging builds an image once, and
# production deploys the very digest staging tested.
#
# Public network access is on: Basic has no private endpoints, and pushes
# come from GitHub-hosted runners. Every pull and push needs an Entra ID token
# with AcrPull or AcrPush; the admin user and anonymous pull are off. The
# pipeline deploys by digest, so a tag that is moved never changes what runs.
resource "azurerm_container_registry" "this" {
  name                = module.names.registry
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  sku                 = "Basic"

  admin_enabled          = false
  anonymous_pull_enabled = false

  tags = var.tags
}

# Only staging's release job builds and pushes.
resource "azurerm_role_assignment" "deploy_staging_push" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.ci["deploy-staging"].principal_id
  principal_type       = "ServicePrincipal"
}

# Each container app pulls with its own identity.
resource "azurerm_role_assignment" "runtime_pull" {
  for_each = local.environments

  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.runtime[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

# `az acr login --name` looks the registry up through Azure Resource Manager
# before it exchanges the Entra ID token; AcrPush grants no ARM read. Reader
# on the registry alone, not on the shared group.
resource "azurerm_role_assignment" "deploy_staging_registry_reader" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["deploy-staging"].principal_id
  principal_type       = "ServicePrincipal"
}
