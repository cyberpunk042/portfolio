# What each CI identity may do. Nothing here is granted at subscription
# scope, and no identity can widen its own rights.

locals {
  role_ids = values(var.grantable_role_ids)

  # Azure attribute-based condition: tf-apply may create or delete a role
  # assignment only if its role is one of the listed GUIDs. Without it, Role
  # Based Access Control Administrator could grant Owner to anyone, itself
  # included. Format from Microsoft's "Delegate Azure role assignment
  # management using conditions" examples.
  role_condition = join(" AND ", [
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", local.role_ids)}}))",
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", local.role_ids)}}))",
  ])
}

# --- tf-plan: read-only ------------------------------------------------------
# Reader on both groups (a plan reads the identities in the state group by
# name), and the state blobs. Plans run with -lock=false, so this identity
# never takes the lease that a lock needs.
resource "azurerm_role_assignment" "tf_plan_reader" {
  for_each = {
    app   = azurerm_resource_group.app.id
    state = azurerm_resource_group.state.id
  }

  scope                = each.value
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-plan"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_plan_state" {
  scope                = azurerm_storage_container.state.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-plan"].principal_id
  principal_type       = "ServicePrincipal"
}

# --- tf-apply: the application group, and nothing else --------------------
resource "azurerm_role_assignment" "tf_apply_contributor" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_apply_rbac" {
  scope                = azurerm_resource_group.app.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply"].principal_id
  principal_type       = "ServicePrincipal"
  description          = "Only the roles in var.grantable_role_ids (condition)."
  condition_version    = "2.0"
  condition            = local.role_condition
}

resource "azurerm_role_assignment" "tf_apply_reader_state" {
  scope                = azurerm_resource_group.state.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "tf_apply_state" {
  scope                = azurerm_storage_container.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.ci["tf-apply"].principal_id
  principal_type       = "ServicePrincipal"
}

# The evaluation and deploy identities get their roles in the application
# stack (infra/iam.tf), on the resources it creates, through the condition.
