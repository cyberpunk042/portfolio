# Unit tests: `terraform test` from bootstrap/. Mock providers stand in for
# Azure and Entra ID, so no account or credentials are needed; computed values
# are generated, the rest comes from the configuration.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      object_id = "00000000-0000-0000-0000-00000000a0a0"
    }
  }

  # Generated strings are not GUIDs; role assignments and app role
  # assignments need well-formed principal IDs.
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock"
      principal_id = "11111111-1111-1111-1111-111111111111"
      client_id    = "22222222-2222-2222-2222-222222222222"
    }
  }

}

mock_provider "azuread" {
  mock_resource "azuread_application" {
    defaults = {
      client_id = "33333333-3333-3333-3333-333333333333"
      id        = "/applications/44444444-4444-4444-4444-444444444444"
    }
  }

  mock_resource "azuread_service_principal" {
    defaults = {
      object_id = "55555555-5555-5555-5555-555555555555"
    }
  }
}

# The state group and account are adopted with import blocks, and mock
# providers cannot import. Overriding them lets the test go through the
# imports while keeping every configured argument for the assertions.
override_resource {
  target = azurerm_resource_group.state
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate" }
}

override_resource {
  target = azurerm_storage_account.state
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.Storage/storageAccounts/acmetfstate" }
}

override_resource {
  target = azurerm_storage_container.state
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.Storage/storageAccounts/acmetfstate/blobServices/default/containers/tfstate" }
}

# The diagnostic setting checks that the workspace ID is well-formed.
override_resource {
  target = azurerm_log_analytics_workspace.state_audit
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.OperationalInsights/workspaces/log-assistant-tfstate" }
}

override_resource {
  target = azurerm_resource_group.app
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant" }
}

variables {
  subscription_id       = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
  tenant_id             = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  state_storage_account = "acmetfstate"
  github_repository = {
    owner    = "acme"
    name     = "assistant"
    owner_id = 1111
    id       = 2222
  }
}

run "subjects_are_exact_and_immutable_by_default" {
  assert {
    condition = { for k, c in azurerm_federated_identity_credential.github : k => c.subject } == {
      "tf-plan/pull_request"                = "repo:acme@1111/assistant@2222:pull_request"
      "tf-apply/environment:infrastructure" = "repo:acme@1111/assistant@2222:environment:infrastructure"
      "eval/pull_request"                   = "repo:acme@1111/assistant@2222:pull_request"
      "eval/ref:refs/heads/main"            = "repo:acme@1111/assistant@2222:ref:refs/heads/main"
      "deploy/ref:refs/heads/main"          = "repo:acme@1111/assistant@2222:ref:refs/heads/main"
      "deploy/environment:production"       = "repo:acme@1111/assistant@2222:environment:production"
    }
    error_message = "Each identity must trust exactly its own contexts, in the immutable subject format."
  }

  assert {
    condition     = alltrue([for c in azurerm_federated_identity_credential.github : !strcontains(c.subject, "*")])
    error_message = "No wildcard subjects."
  }

  assert {
    condition = alltrue([for c in azurerm_federated_identity_credential.github :
      c.issuer == "https://token.actions.githubusercontent.com" && c.audience == tolist(["api://AzureADTokenExchange"])
    ])
    error_message = "Only GitHub Actions tokens, for the token-exchange audience, are trusted."
  }

  assert {
    condition     = alltrue([for c in azurerm_federated_identity_credential.github : can(regex("^[A-Za-z0-9-]+$", c.name))])
    error_message = "Federated credential names may only hold letters, digits and dashes."
  }
}

run "legacy_subjects_when_asked" {
  variables {
    oidc_subject_format = "legacy"
  }

  assert {
    condition     = azurerm_federated_identity_credential.github["deploy/environment:production"].subject == "repo:acme/assistant:environment:production"
    error_message = "The legacy format is repo:OWNER/REPO:<context>."
  }
}

run "only_main_can_change_anything" {
  assert {
    condition = alltrue([for k, c in azurerm_federated_identity_credential.github :
      !contains(["tf-apply", "deploy"], split("/", k)[0]) || !endswith(c.subject, ":pull_request")
    ])
    error_message = "tf-apply and deploy must never be usable from a pull request."
  }
}

run "role_admin_is_bounded_to_listed_roles" {
  assert {
    condition     = azurerm_role_assignment.tf_apply_rbac.condition_version == "2.0"
    error_message = "The role-assignment condition needs condition version 2.0."
  }

  assert {
    condition = alltrue([for id in values(var.grantable_role_ids) :
      length(regexall(id, azurerm_role_assignment.tf_apply_rbac.condition)) == 2
    ])
    error_message = "Every grantable role must appear in both the write and the delete clause."
  }

  assert {
    condition = (
      strcontains(azurerm_role_assignment.tf_apply_rbac.condition, "ActionMatches{'Microsoft.Authorization/roleAssignments/write'}") &&
      strcontains(azurerm_role_assignment.tf_apply_rbac.condition, "ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}")
    )
    error_message = "The condition must cover both creating and deleting role assignments."
  }

  assert {
    condition     = azurerm_role_assignment.tf_apply_rbac.scope == azurerm_resource_group.app.id && azurerm_role_assignment.tf_apply_contributor.scope == azurerm_resource_group.app.id
    error_message = "tf-apply's write rights are on the application group only."
  }
}

run "owner_cannot_be_made_grantable" {
  command = plan

  variables {
    grantable_role_ids = { Owner = "8e3af657-a8ff-443c-a75c-2fe8c4bcb635" }
  }

  expect_failures = [var.grantable_role_ids]
}

run "plan_identity_is_read_only" {
  assert {
    condition     = alltrue([for a in azurerm_role_assignment.tf_plan_reader : a.role_definition_name == "Reader"])
    error_message = "tf-plan reads resources with Reader only."
  }

  assert {
    condition     = azurerm_role_assignment.tf_plan_state.role_definition_name == "Storage Blob Data Reader"
    error_message = "tf-plan reads the state and never writes it."
  }
}

run "state_is_entra_only_and_versioned" {
  assert {
    condition = (
      azurerm_storage_account.state.shared_access_key_enabled == false &&
      azurerm_storage_account.state.default_to_oauth_authentication == true &&
      azurerm_storage_account.state.allow_nested_items_to_be_public == false &&
      azurerm_storage_account.state.min_tls_version == "TLS1_2"
    )
    error_message = "The state account accepts Entra ID tokens only, over TLS 1.2+, with no public blobs."
  }

  assert {
    condition     = azurerm_storage_account.state.blob_properties[0].versioning_enabled == true
    error_message = "Every state write must keep the previous version."
  }

  assert {
    condition     = azurerm_storage_account.state.infrastructure_encryption_enabled == true && azurerm_storage_account.state.account_replication_type == "GZRS"
    error_message = "The state is encrypted twice and survives a zone or region outage."
  }

  assert {
    condition     = azurerm_management_lock.state.lock_level == "CanNotDelete"
    error_message = "The state account must be locked against deletion."
  }
}

run "api_requires_an_assigned_role" {
  assert {
    condition     = azuread_service_principal.api.app_role_assignment_required == true
    error_message = "Entra ID must refuse tokens to clients without the app role."
  }

  assert {
    condition     = azuread_application.api.api[0].requested_access_token_version == 2
    error_message = "The container app validates v2 tokens."
  }

  assert {
    condition     = one(azuread_application.api.app_role).allowed_member_types == toset(["Application"])
    error_message = "The role is for applications (workload identities), not users."
  }

  assert {
    condition     = azuread_app_role_assignment.eval.principal_object_id == azurerm_user_assigned_identity.ci["eval"].principal_id
    error_message = "The evaluation identity is the client the pipeline uses."
  }

  assert {
    condition     = azuread_application_identifier_uri.api.identifier_uri == "api://33333333-3333-3333-3333-333333333333"
    error_message = "The API is identified as api://<client ID>, which API_SCOPE is built from."
  }
}

run "outputs_are_the_workflow_variables" {
  assert {
    condition = toset(keys(output.github_variables)) == toset([
      "AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_TF_PLAN_CLIENT_ID", "AZURE_TF_APPLY_CLIENT_ID",
      "AZURE_EVAL_CLIENT_ID", "AZURE_DEPLOY_CLIENT_ID", "AZURE_LOCATION", "AZURE_RESOURCE_GROUP",
      "AZURE_NAME", "API_CLIENT_ID", "API_SCOPE", "TF_STATE_STORAGE",
    ])
    error_message = "github_variables must hold exactly the variables the workflows read."
  }

  assert {
    condition     = output.github_variables.API_SCOPE == "api://33333333-3333-3333-3333-333333333333/.default"
    error_message = "API_SCOPE is the API's identifier URI with /.default."
  }
}

run "state_access_is_logged_out_of_reach" {
  assert {
    condition = (
      azurerm_monitor_diagnostic_setting.state_blobs.target_resource_id == "${azurerm_storage_account.state.id}/blobServices/default" &&
      azurerm_monitor_diagnostic_setting.state_blobs.log_analytics_workspace_id == azurerm_log_analytics_workspace.state_audit.id &&
      toset([for l in azurerm_monitor_diagnostic_setting.state_blobs.enabled_log : l.category]) == toset(["StorageRead", "StorageWrite", "StorageDelete"])
    )
    error_message = "Every read, write and delete on the state's blobs goes to the audit workspace."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.state_audit.resource_group_name == azurerm_resource_group.state.name
    error_message = "The access logs live in the state resource group, where only administrators can write."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.state_audit.local_authentication_enabled == false
    error_message = "The audit workspace accepts Entra ID only."
  }

  assert {
    condition     = azurerm_management_lock.state_audit.lock_level == "CanNotDelete" && azurerm_management_lock.state_audit.scope == azurerm_log_analytics_workspace.state_audit.id
    error_message = "The audit workspace cannot be deleted while its lock exists."
  }
}

run "state_log_retention_is_bounded" {
  command = plan

  variables {
    state_log_retention_days = 7
  }

  expect_failures = [var.state_log_retention_days]
}
