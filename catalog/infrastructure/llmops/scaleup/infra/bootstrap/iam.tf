# What each CI identity may do at the level of resource groups and state.
# Nothing is granted at subscription scope, and no identity can widen its own
# rights. Roles on the resources an environment creates are granted by that
# environment (modules/environment/iam.tf), within the condition below.

locals {
  role_ids = values(var.grantable_role_ids)

  # Azure attribute-based condition: tf-apply-<env> may create or delete a
  # role assignment only if its role is one of the listed GUIDs. Without it,
  # Role Based Access Control Administrator could grant Owner to anyone,
  # itself included. Format from Microsoft's "Delegate Azure role assignment
  # management using conditions" examples.
  role_condition = join(" AND ", [
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", local.role_ids)}}))",
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", local.role_ids)}}))",
  ])

  all_groups = merge(
    { state = azurerm_resource_group.state.id, shared = azurerm_resource_group.shared.id },
    { for env in local.environments : env => azurerm_resource_group.environment[env].id },
  )
}

# --- tf-plan: read-only, every root ------------------------------------------
# Plans run with -lock=false, so this identity never takes the lease that a
# lock needs: reading the state blobs is enough.
resource "azurerm_role_assignment" "tf_plan_reader" {
  for_each = local.all_groups

  scope                = each.value
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-plan"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_plan_state" {
  for_each = local.environments

  scope                = azurerm_storage_container.environment[each.key].id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-plan"].principal_id
  principal_type       = "ServicePrincipal"
}

# --- tf-apply-<env>: its environment's group, and nothing else -------------
resource "azurerm_role_assignment" "tf_apply_contributor" {
  for_each = local.environments

  scope                = azurerm_resource_group.environment[each.key].id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply-${each.key}"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_apply_rbac" {
  for_each = local.environments

  scope                = azurerm_resource_group.environment[each.key].id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply-${each.key}"].principal_id
  principal_type       = "ServicePrincipal"
  description          = "Only the roles in var.grantable_role_ids (condition)."
  condition_version    = "2.0"
  condition            = local.role_condition
}

# Reads the identities and the registry it references, changes neither.
resource "azurerm_role_assignment" "tf_apply_shared_reader" {
  for_each = local.environments

  scope                = azurerm_resource_group.shared.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply-${each.key}"].principal_id
  principal_type       = "ServicePrincipal"
}

# Its own state container only: staging cannot touch production's state.
resource "azurerm_role_assignment" "tf_apply_state" {
  for_each = local.environments

  scope                = azurerm_storage_container.environment[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply-${each.key}"].principal_id
  principal_type       = "ServicePrincipal"
}
