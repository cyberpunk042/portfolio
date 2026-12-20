# Unit tests: `terraform test` from bootstrap/. Mock providers stand in for
# Azure, Entra ID and GitHub, so no account or credentials are needed;
# computed values are generated, the rest comes from the configuration.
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
      id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock"
      principal_id = "11111111-1111-1111-1111-111111111111"
      client_id    = "22222222-2222-2222-2222-222222222222"
    }
  }

  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-mock"
    }
  }

  mock_resource "azurerm_container_registry" {
    defaults = {
      id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ContainerRegistry/registries/crassistantk3x9"
      login_server = "crassistantk3x9.azurecr.io"
    }
  }

  mock_resource "azurerm_storage_container" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.Storage/storageAccounts/acmetfstate/blobServices/default/containers/mock"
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

# Each environment's subscription: the landing zones. Well-formed IDs where
# a resource checks the IDs it is given.
mock_provider "azurerm" {
  alias = "staging"

  mock_data "azurerm_subscription" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd" }
  }
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-mock" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-mock/subnets/mock" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/networkSecurityGroups/mock" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/privateDnsZones/mock" }
  }
  mock_resource "azurerm_nat_gateway" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/natGateways/mock" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = { id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/resourceGroups/rg-mock/providers/Microsoft.Network/publicIPAddresses/mock" }
  }
  mock_resource "azurerm_role_definition" {
    defaults = { role_definition_resource_id = "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/providers/Microsoft.Authorization/roleDefinitions/99999999-9999-9999-9999-999999999999" }
  }
}

mock_provider "azurerm" {
  alias = "production"

  mock_data "azurerm_subscription" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee" }
  }
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-mock" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-mock/subnets/mock" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/networkSecurityGroups/mock" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/privateDnsZones/mock" }
  }
  mock_resource "azurerm_nat_gateway" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/natGateways/mock" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = { id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/resourceGroups/rg-mock/providers/Microsoft.Network/publicIPAddresses/mock" }
  }
  mock_resource "azurerm_role_definition" {
    defaults = { role_definition_resource_id = "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/providers/Microsoft.Authorization/roleDefinitions/99999999-9999-9999-9999-999999999999" }
  }
}

mock_provider "azapi" {}

override_resource {
  target = module.landing_zone_staging.azapi_resource.runner_network_settings
  values = { output = { tags = { GitHubId = "STAGING0123456789" } } }
}

override_resource {
  target = module.landing_zone_production.azapi_resource.runner_network_settings
  values = { output = { tags = { GitHubId = "PRODUCTION0123456" } } }
}

mock_provider "github" {}

# The state group, account and bootstrap container are adopted with import
# blocks, and mock providers cannot import. Overriding them lets the test go
# through the imports while keeping every configured argument for the
# assertions.
override_resource {
  target = azurerm_resource_group.state
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate" }
}

override_resource {
  target = azurerm_storage_account.state
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.Storage/storageAccounts/acmetfstate" }
}

# The diagnostic setting checks that the workspace ID is well-formed.
override_resource {
  target = azurerm_log_analytics_workspace.state_audit
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.OperationalInsights/workspaces/log-assistant-tfstate" }
}

override_resource {
  target = azurerm_storage_container.bootstrap
  values = { id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-tfstate/providers/Microsoft.Storage/storageAccounts/acmetfstate/blobServices/default/containers/tfstate" }
}

variables {
  subscription_ids = {
    shared     = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
    staging    = "dddddddd-dddd-dddd-dddd-dddddddddddd"
    production = "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee"
  }
  tenant_id             = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  state_storage_account = "acmetfstate"
  unique_suffix         = "k3x9"
  github_repository = {
    owner    = "acme"
    name     = "assistant"
    owner_id = 1111
    id       = 2222
  }
  production_reviewers = { users = [3333] }
  model_risk_reviewers = { teams = [5555] }
  github_business_id   = "123456"
}

run "every_identity_trusts_exactly_one_environment" {
  assert {
    condition = { for k, c in azurerm_federated_identity_credential.github : k => c.subject } == {
      "tf-plan"             = "repo:acme@1111/assistant@2222:environment:infra-plan"
      "tf-apply-staging"    = "repo:acme@1111/assistant@2222:environment:infra-staging"
      "tf-apply-production" = "repo:acme@1111/assistant@2222:environment:infra-production"
      "ci-staging"          = "repo:acme@1111/assistant@2222:environment:evaluation"
      "ci-production"       = "repo:acme@1111/assistant@2222:environment:evaluation-production"
      "deploy-staging"      = "repo:acme@1111/assistant@2222:environment:staging"
      "deploy-production"   = "repo:acme@1111/assistant@2222:environment:production"
    }
    error_message = "Each identity must trust its own GitHub environment and nothing else, in the immutable subject format."
  }

  assert {
    condition = alltrue([for c in azurerm_federated_identity_credential.github :
      c.issuer == "https://token.actions.githubusercontent.com" && c.audience == tolist(["api://AzureADTokenExchange"]) && !strcontains(c.subject, "*")
    ])
    error_message = "Only GitHub Actions tokens, for the token-exchange audience, with exact subjects."
  }

  assert {
    condition     = alltrue([for c in azurerm_federated_identity_credential.github : can(regex("^[A-Za-z0-9-]+$", c.name))])
    error_message = "Federated credential names may only hold letters, digits and dashes."
  }

  assert {
    condition     = length(azurerm_user_assigned_identity.runtime) == 2 && alltrue([for i in azurerm_user_assigned_identity.runtime : i.resource_group_name == "rg-assistant-shared"])
    error_message = "One runtime identity per environment, in the shared group, with no federated credential."
  }
}

run "legacy_subjects_when_asked" {
  variables {
    oidc_subject_format = "legacy"
  }

  assert {
    condition     = azurerm_federated_identity_credential.github["deploy-production"].subject == "repo:acme/assistant:environment:production"
    error_message = "The legacy format is repo:OWNER/REPO:<context>."
  }
}

run "github_environments_gate_the_identities" {
  assert {
    condition = toset(keys(github_repository_environment.this)) == toset([
      "infra-plan", "infra-staging", "infra-production", "evaluation", "staging", "model-risk", "evaluation-production", "production",
    ])
    error_message = "One GitHub environment per identity, and model-risk."
  }

  assert {
    condition = alltrue([for name in ["infra-production", "production"] :
      github_repository_environment.this[name].prevent_self_review == true &&
      contains(one(github_repository_environment.this[name].reviewers).users, 3333)
    ])
    error_message = "Production applies and releases need a reviewer who did not start the run."
  }

  assert {
    condition = (
      github_repository_environment.this["model-risk"].prevent_self_review == true &&
      toset(one(github_repository_environment.this["model-risk"].reviewers).teams) == toset([5555]) &&
      !contains(one(github_repository_environment.this["model-risk"].reviewers).users, 3333)
    )
    error_message = "Model risk is approved by its own reviewers, not the release managers."
  }

  assert {
    condition     = alltrue([for e in github_repository_environment.this : e.can_admins_bypass == false])
    error_message = "No administrator may bypass an environment's rules."
  }

  assert {
    condition = toset(keys(github_repository_environment_deployment_policy.branch)) == toset([
      "infra-staging", "infra-production", "staging", "model-risk", "evaluation-production", "production",
    ]) && alltrue([for p in github_repository_environment_deployment_policy.branch : p.branch_pattern == "main"])
    error_message = "Every environment that can change Azure runs from main only; only infra-plan and evaluation serve pull requests."
  }

  assert {
    condition     = length(github_repository_environment.this["evaluation"].deployment_branch_policy) == 0 && length(github_repository_environment.this["infra-plan"].deployment_branch_policy) == 0
    error_message = "infra-plan and evaluation must accept pull request branches."
  }
}

run "pull_request_identities_cannot_deploy" {
  # infra-plan and evaluation accept any branch: their identities must not
  # hold a write role on Azure resources groups, the registry or the apps.
  assert {
    condition     = alltrue([for a in azurerm_role_assignment.tf_plan_reader : a.role_definition_name == "Reader"]) && alltrue([for a in azurerm_role_assignment.tf_plan_state : a.role_definition_name == "Storage Blob Data Reader"])
    error_message = "tf-plan reads resources and state, and writes nothing."
  }

  assert {
    condition     = azurerm_role_assignment.deploy_staging_push.principal_id == azurerm_user_assigned_identity.ci["deploy-staging"].principal_id
    error_message = "Only staging's deploy identity pushes images."
  }
}

run "environment_variables_follow_the_target" {
  assert {
    condition     = github_actions_environment_variable.this["evaluation/GATEWAY_URL"].value == "https://apim-assistant-staging-k3x9.azure-api.net/llm"
    error_message = "evaluation acts on staging."
  }

  assert {
    condition     = github_actions_environment_variable.this["evaluation-production/SEARCH_ENDPOINT"].value == "https://srch-assistant-production-k3x9.search.windows.net"
    error_message = "evaluation-production acts on production."
  }

  assert {
    condition     = github_actions_environment_variable.this["production/TRACE_SAMPLE_RATE"].value == "0.02" && github_actions_environment_variable.this["staging/TRACE_SAMPLE_RATE"].value == "0"
    error_message = "Only production writes traces by default."
  }

  assert {
    condition     = length([for k in keys(github_actions_environment_variable.this) : k if startswith(k, "infra-plan/")]) == 1
    error_message = "infra-plan gets only its client ID."
  }

  assert {
    condition     = length([for k in keys(github_actions_environment_variable.this) : k if startswith(k, "model-risk/")]) == 0
    error_message = "model-risk unlocks no identity and no environment: it holds no variable."
  }

  assert {
    condition = (
      github_actions_environment_variable.this["evaluation/AZURE_SUBSCRIPTION_ID"].value == "dddddddd-dddd-dddd-dddd-dddddddddddd" &&
      github_actions_environment_variable.this["production/AZURE_SUBSCRIPTION_ID"].value == "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee"
    )
    error_message = "Each job signs in to the subscription of the environment it acts on."
  }

  assert {
    condition = toset(keys(github_actions_variable.this)) == toset([
      "AZURE_TENANT_ID", "AZURE_LOCATION", "AZURE_NAME", "AZURE_UNIQUE_SUFFIX",
      "TF_STATE_STORAGE", "ACR_LOGIN_SERVER", "CHAT_DEPLOYMENT", "EMBEDDING_DEPLOYMENT", "JUDGE_DEPLOYMENT",
      "JUDGE_IS_REASONING_MODEL", "API_CLIENT_ID_STAGING", "API_CLIENT_ID_PRODUCTION",
      "SHARED_SUBSCRIPTION_ID", "STAGING_SUBSCRIPTION_ID", "PRODUCTION_SUBSCRIPTION_ID",
    ])
    error_message = "Repository variables must be exactly what the workflows read; no repository-wide AZURE_SUBSCRIPTION_ID."
  }

  assert {
    condition     = github_actions_environment_variable.this["evaluation/API_SCOPE"].value == "api://33333333-3333-3333-3333-333333333333/.default"
    error_message = "API_SCOPE is the API's identifier URI with /.default."
  }
}

run "role_admin_is_bounded_to_listed_roles" {
  # The landing zones attach this condition to tf-apply's role-assignment
  # rights in each environment's group (modules/landing-zone, its own tests).
  assert {
    condition = alltrue([
      for id in values(var.grantable_role_ids) : length(regexall(id, local.role_condition)) == 2
    ])
    error_message = "Every grantable role must appear in both the write and the delete clause."
  }

  assert {
    condition     = contains(values(var.grantable_role_ids), "a97b65f3-24c7-4388-baec-2e87135dc908")
    error_message = "Cognitive Services User is grantable: the gateway's identity needs it on Content Safety."
  }
}

run "each_environment_has_its_own_landing_zone" {
  assert {
    condition = (
      endswith(output.resource_groups["staging"], "/rg-mock") &&
      startswith(output.resource_groups["staging"], "/subscriptions/dddddddd-dddd-dddd-dddd-dddddddddddd/") &&
      startswith(output.resource_groups["production-network"], "/subscriptions/eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee/")
    )
    error_message = "Each environment's groups are in its own subscription."
  }

  assert {
    condition     = output.runner_network_settings_ids == { staging = "STAGING0123456789", production = "PRODUCTION0123456" }
    error_message = "One runner network per environment, each with its own GitHubId."
  }
}

run "three_distinct_subscriptions" {
  command = plan

  variables {
    subscription_ids = {
      shared     = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      staging    = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      production = "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee"
    }
  }

  expect_failures = [var.subscription_ids]
}

run "model_risk_needs_a_reviewer" {
  command = plan

  variables {
    model_risk_reviewers = { users = [], teams = [] }
  }

  expect_failures = [var.model_risk_reviewers]
}

run "owner_cannot_be_made_grantable" {
  command = plan

  variables {
    grantable_role_ids = { Owner = "8e3af657-a8ff-443c-a75c-2fe8c4bcb635" }
  }

  expect_failures = [var.grantable_role_ids]
}

run "production_needs_a_reviewer" {
  command = plan

  variables {
    production_reviewers = { users = [], teams = [] }
  }

  expect_failures = [var.production_reviewers]
}

run "traces_stay_rare" {
  command = plan

  variables {
    trace_sample_rate = { staging = 0, production = 0.5 }
  }

  expect_failures = [var.trace_sample_rate]
}

run "state_is_split_per_root" {
  assert {
    condition     = toset([for c in azurerm_storage_container.environment : c.name]) == toset(["tfstate-staging", "tfstate-production"])
    error_message = "One state container per environment root."
  }

  assert {
    condition     = alltrue([for c in azurerm_storage_container.environment : c.container_access_type == "private"])
    error_message = "State containers are private."
  }

  assert {
    condition = (
      azurerm_storage_account.state.shared_access_key_enabled == false &&
      azurerm_storage_account.state.blob_properties[0].versioning_enabled == true &&
      azurerm_management_lock.state.lock_level == "CanNotDelete"
    )
    error_message = "The state account is Entra-only, versioned and locked."
  }
}

run "registry_is_keyless_and_private" {
  assert {
    condition     = azurerm_container_registry.this.admin_enabled == false && azurerm_container_registry.this.anonymous_pull_enabled == false
    error_message = "The registry accepts Entra ID tokens only."
  }

  assert {
    condition = (
      azurerm_container_registry.this.sku == "Premium" &&
      azurerm_container_registry.this.public_network_access_enabled == false &&
      azurerm_container_registry.this.network_rule_bypass_option == "None"
    )
    error_message = "The registry is reached only through the environments' private endpoints."
  }

  assert {
    condition = (
      azurerm_subscription_policy_assignment.registry_private.policy_definition_id == "/providers/Microsoft.Authorization/policyDefinitions/0fdf0491-d080-4575-b627-ad0e843cba0f" &&
      jsondecode(azurerm_subscription_policy_assignment.registry_private.parameters).effect.value == "Deny"
    )
    error_message = "Azure refuses a public registry in the shared subscription."
  }
}

run "main_needs_code_owners" {
  assert {
    condition     = one(one(github_repository_ruleset.main.rules).pull_request).require_code_owner_review == true
    error_message = "Changes to model-risk-owned paths need model risk's approval."
  }
}

run "apis_are_separate_per_environment" {
  assert {
    condition = alltrue([for env in ["staging", "production"] :
      azuread_service_principal.api[env].app_role_assignment_required == true &&
      azuread_application.api[env].api[0].requested_access_token_version == 2
    ])
    error_message = "Each API refuses clients without its role, and issues v2 tokens."
  }

  assert {
    condition     = local.ask_role_id["staging"] != local.ask_role_id["production"]
    error_message = "Each environment's role has its own ID."
  }

  assert {
    condition = alltrue([for env in ["staging", "production"] :
      azuread_app_role_assignment.ci[env].principal_object_id == azurerm_user_assigned_identity.ci["ci-${env}"].principal_id
    ])
    error_message = "Each environment's CI identity is the client of its API."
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
