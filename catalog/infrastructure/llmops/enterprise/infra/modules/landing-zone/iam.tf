# What the Terraform identities may do in this subscription. Nothing at
# subscription scope.
#
#   tf-apply-<env>  manages the environment group (Contributor, and role
#                   assignments limited to the bootstrap's list); reads the
#                   network group, and may attach to it: join a subnet, link
#                   a private DNS zone. It cannot change the network itself,
#                   its security groups, its routes or its DNS records.
#   tf-plan         reads both groups.

resource "azurerm_role_assignment" "tf_apply_contributor" {
  scope                = azurerm_resource_group.environment.id
  role_definition_name = "Contributor"
  principal_id         = var.identities.tf_apply
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_apply_rbac" {
  scope                = azurerm_resource_group.environment.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = var.identities.tf_apply
  principal_type       = "ServicePrincipal"
  description          = "Only the roles in the bootstrap's grantable_role_ids (condition)."
  condition_version    = "2.0"
  condition            = var.role_assignment_condition
}

resource "azurerm_role_assignment" "tf_apply_network_reader" {
  scope                = azurerm_resource_group.network.id
  role_definition_name = "Reader"
  principal_id         = var.identities.tf_apply
  principal_type       = "ServicePrincipal"
}

# The join actions only: what creating a private endpoint, integrating API
# Management or Container Apps with a subnet, and linking a private DNS zone
# to the network check on the network's side.
resource "azurerm_role_definition" "network_joiner" {
  name        = "${var.name} network joiner (${var.environment})"
  scope       = azurerm_resource_group.network.id
  description = "Attach resources to the ${var.environment} network: join its subnets and private DNS zones, link a zone to it. No change to the network itself."

  permissions {
    actions = [
      "Microsoft.Network/virtualNetworks/subnets/join/action",
      "Microsoft.Network/virtualNetworks/join/action",
      "Microsoft.Network/privateDnsZones/join/action",
    ]
  }

  assignable_scopes = [azurerm_resource_group.network.id]
}

resource "azurerm_role_assignment" "tf_apply_network_joiner" {
  scope              = azurerm_resource_group.network.id
  role_definition_id = azurerm_role_definition.network_joiner.role_definition_resource_id
  principal_id       = var.identities.tf_apply
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_plan_reader" {
  for_each = {
    environment = azurerm_resource_group.environment.id
    network     = azurerm_resource_group.network.id
  }

  scope                = each.value
  role_definition_name = "Reader"
  principal_id         = var.identities.tf_plan
  principal_type       = "ServicePrincipal"
}
