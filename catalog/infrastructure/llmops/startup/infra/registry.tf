# Public network access is on: Basic has no private endpoints, and pushes
# come from GitHub-hosted runners. Every pull and push needs an Entra ID token
# with AcrPull or AcrPush; the admin user and anonymous pull are off. The
# pipeline deploys by digest, so a tag that is moved never changes what runs.
resource "azurerm_container_registry" "this" {
  name                = "cr${var.name}${var.unique_suffix}"
  resource_group_name = data.azurerm_resource_group.app.name
  location            = local.location
  sku                 = "Basic"

  admin_enabled          = false
  anonymous_pull_enabled = false

  tags = local.tags
}
