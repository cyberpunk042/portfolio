# One environment of the assistant: everything staging (or production) runs
# on, in the resource group the bootstrap created for it. The two roots,
# environments/staging and environments/production, call this module with
# different sizes; the shape is the same, so staging rehearses production.

module "names" {
  source = "../naming"

  name          = var.name
  unique_suffix = var.unique_suffix
}

locals {
  n           = module.names.environments[var.environment]
  deployments = module.names.deployments
  tags        = merge(var.tags, { managed-by = "terraform", stack = "llmops-scaleup", environment = var.environment })
}

data "azurerm_resource_group" "this" {
  name = local.n.resource_group
}

# The identities live in the shared group, out of tf-apply's reach (it has
# Reader there): this module only reads them to grant their roles.
data "azurerm_user_assigned_identity" "this" {
  for_each = {
    ci      = local.n.ci
    deploy  = local.n.deploy
    runtime = local.n.runtime
  }

  name                = each.value
  resource_group_name = module.names.shared_resource_group
}

data "azurerm_container_registry" "shared" {
  name                = module.names.registry
  resource_group_name = module.names.shared_resource_group
}
