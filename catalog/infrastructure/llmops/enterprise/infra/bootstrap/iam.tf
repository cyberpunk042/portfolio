# What each CI identity may do in the shared subscription: the state and the
# shared group. Their rights in the environments' subscriptions are granted
# by the landing zones (modules/landing-zone/iam.tf), with the condition
# below. Nothing is granted at subscription scope, and no identity can widen
# its own rights. Roles on the resources an environment creates are granted
# by that environment (modules/environment/iam.tf), within the condition.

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

  shared_groups = {
    state  = azurerm_resource_group.state.id
    shared = azurerm_resource_group.shared.id
  }
}

# --- tf-plan: read-only, every root ------------------------------------------
# Plans run with -lock=false, so this identity never takes the lease that a
# lock needs: reading the state blobs is enough. Its Reader on the
# environments' groups comes from the landing zones.
resource "azurerm_role_assignment" "tf_plan_reader" {
  for_each = local.shared_groups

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

# --- tf-apply-<env> ------------------------------------------------------------
# Its environment's group (Contributor, bounded role assignments) and the
# network join actions: modules/landing-zone/iam.tf, in its subscription.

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
