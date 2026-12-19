data "azurerm_resource_group" "app" {
  name = var.resource_group_name
}

# The CI identities live in the bootstrap's state group, out of tf-apply's
# reach; this stack only reads them to grant their roles.
data "azurerm_user_assigned_identity" "ci" {
  for_each = toset(["eval", "deploy"])

  name                = "id-${var.name}-${each.key}"
  resource_group_name = "rg-${var.name}-tfstate"
}

locals {
  location  = data.azurerm_resource_group.app.location
  tags      = merge(var.tags, { managed-by = "terraform", stack = "llmops-startup" })
  subdomain = "${var.name}-${var.unique_suffix}"
  project   = "assistant"
}
