# One environment of the assistant: everything staging (or production) runs
# on, in the resource group the bootstrap's landing zone created for it, in
# the environment's own subscription. The two roots, environments/staging
# and environments/production, call this module with different sizes; the
# shape is the same, so staging rehearses production.
#
# Every service has public network access disabled and a private endpoint
# in the environment's network (network.tf); the network itself belongs to
# the bootstrap, and this module only attaches to it.

module "names" {
  source = "../naming"

  name          = var.name
  unique_suffix = var.unique_suffix
}

locals {
  n           = module.names.environments[var.environment]
  deployments = module.names.deployments
  tags        = merge(var.tags, { managed-by = "terraform", stack = "llmops-enterprise", environment = var.environment })
}

data "azurerm_resource_group" "this" {
  name = local.n.resource_group
}

# The network, from the landing zone (bootstrap). Read-only here: tf-apply
# has Reader on its group, and may only join it (landing-zone iam.tf).
data "azurerm_virtual_network" "this" {
  name                = local.n.vnet
  resource_group_name = local.n.network_group
}

data "azurerm_subnet" "this" {
  for_each = module.names.subnets

  name                 = each.value
  virtual_network_name = data.azurerm_virtual_network.this.name
  resource_group_name  = local.n.network_group
}

data "azurerm_private_dns_zone" "this" {
  for_each = module.names.private_dns_zones

  name                = each.value
  resource_group_name = local.n.network_group
}
