# One registry for both environments: staging builds an image once, and
# production deploys the very digest staging tested.
#
# Premium, for private endpoints: public network access is disabled, and
# each environment reaches the registry through its own private endpoint
# (modules/landing-zone/network.tf): the staging runners push, each
# environment's container app pulls. No trusted-service bypass: nothing
# reaches it from outside those networks. Every pull and push also needs an
# Entra ID token with AcrPull or AcrPush; the admin user and anonymous pull
# are off. The pipeline deploys by digest, so a tag that is moved never
# changes what runs.
resource "azurerm_container_registry" "this" {
  name                = module.names.registry
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  sku                 = "Premium"

  admin_enabled                 = false
  anonymous_pull_enabled        = false
  public_network_access_enabled = false
  network_rule_bypass_option    = "None"
  zone_redundancy_enabled       = true

  tags = var.tags

  depends_on = [azurerm_resource_provider_registration.this]
}

# Azure refuses, in the shared subscription, any registry with public
# network access (built-in definition, Deny effect).
resource "azurerm_subscription_policy_assignment" "registry_private" {
  name                 = "${var.name}-registry-network"
  display_name         = "${var.name} shared: container registries must not be reachable from the internet."
  subscription_id      = "/subscriptions/${var.subscription_ids.shared}"
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/0fdf0491-d080-4575-b627-ad0e843cba0f"
  enforce              = true

  parameters = jsonencode({
    effect = { value = "Deny" }
  })

  non_compliance_message {
    content = "Container registries must have public network access disabled (LLMOps Enterprise infrastructure README §4)."
  }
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
# on the registry alone, not on the shared group. It also makes the shared
# subscription visible to the identity's sign-in, which the release job
# names with --subscription.
resource "azurerm_role_assignment" "deploy_staging_registry_reader" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["deploy-staging"].principal_id
  principal_type       = "ServicePrincipal"
}
