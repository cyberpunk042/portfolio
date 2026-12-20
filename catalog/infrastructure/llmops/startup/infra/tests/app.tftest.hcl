# Unit tests: `terraform test` from infra/. Mock providers stand in for Azure,
# so no account or credentials are needed.
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = {
      id       = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant"
      location = "swedencentral"
    }
  }

  mock_data "azurerm_user_assigned_identity" {
    defaults = {
      client_id    = "66666666-6666-6666-6666-666666666666"
      principal_id = "77777777-7777-7777-7777-777777777777"
    }
  }

  # Generated strings are not resource IDs or GUIDs where the configuration
  # needs them.
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-runtime"
      client_id    = "88888888-8888-8888-8888-888888888888"
      principal_id = "99999999-9999-9999-9999-999999999999"
    }
  }

  mock_resource "azurerm_container_app" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.App/containerApps/ca-assistant"
    }
  }

  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.OperationalInsights/workspaces/log-assistant"
    }
  }

  mock_resource "azurerm_container_app_environment" {
    defaults = {
      id             = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.App/managedEnvironments/cae-assistant"
      default_domain = "calmriver-1234.swedencentral.azurecontainerapps.io"
    }
  }

  mock_resource "azurerm_cognitive_account" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.CognitiveServices/accounts/ais-assistant-x7k2"
    }
  }

  mock_resource "azurerm_cognitive_account_project" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.CognitiveServices/accounts/ais-assistant-x7k2/projects/assistant"
    }
  }

  mock_resource "azurerm_container_registry" {
    defaults = {
      id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant/providers/Microsoft.ContainerRegistry/registries/crassistantx7k2"
      login_server = "crassistantx7k2.azurecr.io"
    }
  }
}

mock_provider "azapi" {}

variables {
  subscription_id     = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
  tenant_id           = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  resource_group_name = "rg-assistant"
  api_client_id       = "33333333-3333-3333-3333-333333333333"
  unique_suffix       = "x7k2"
  budget = {
    amount         = 100
    start_date     = "2027-01-01T00:00:00Z"
    contact_emails = ["ops@example.com"]
  }
}

run "foundry_accepts_no_keys" {
  assert {
    condition     = azurerm_cognitive_account.foundry.local_auth_enabled == false
    error_message = "API keys must stay switched off: the evaluation identity's Foundry User role can list them."
  }

  assert {
    condition     = azurerm_cognitive_account.foundry.kind == "AIServices" && azurerm_cognitive_account.foundry.project_management_enabled == true
    error_message = "A Foundry resource with projects (the safety evaluators run in the project)."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "Log Analytics accepts Entra ID only."
  }

  # The legacy log-analytics destination writes with the workspace's shared
  # key, which the workspace refuses: logs must go through Azure Monitor.
  assert {
    condition     = azurerm_container_app_environment.this.logs_destination == "azure-monitor"
    error_message = "Container Apps logs go through Azure Monitor, not the shared-key log-analytics destination."
  }

  assert {
    condition = (
      azurerm_monitor_diagnostic_setting.environment_logs.log_analytics_workspace_id == azurerm_log_analytics_workspace.this.id &&
      azurerm_monitor_diagnostic_setting.environment_logs.log_analytics_destination_type == "Dedicated" &&
      toset([for l in azurerm_monitor_diagnostic_setting.environment_logs.enabled_log : l.category]) == toset(["ContainerAppConsoleLogs", "ContainerAppSystemLogs"])
    )
    error_message = "The environment's console and system logs go to the workspace, in resource-specific tables."
  }

  assert {
    condition     = azurerm_container_registry.this.admin_enabled == false && azurerm_container_registry.this.anonymous_pull_enabled == false
    error_message = "The registry has no admin user and no anonymous pull."
  }
}

run "models_are_pinned_and_the_judge_is_separate" {
  assert {
    condition     = alltrue([for d in azurerm_cognitive_deployment.this : d.version_upgrade_option == "NoAutoUpgrade"])
    error_message = "No deployment may be upgraded without a pull request."
  }

  assert {
    condition     = alltrue([for d in azurerm_cognitive_deployment.this : d.model[0].version != ""])
    error_message = "Every deployment names an exact model version."
  }

  assert {
    condition     = toset(keys(azurerm_cognitive_deployment.this)) == toset(["chat", "judge"])
    error_message = "The judge is its own deployment, next to the assistant's."
  }
}

run "endpoint_requires_entra_id" {
  assert {
    condition     = azapi_resource.auth.body.properties.globalValidation.unauthenticatedClientAction == "Return401"
    error_message = "A request without a valid token gets 401."
  }

  assert {
    condition     = azapi_resource.auth.body.properties.globalValidation.excludedPaths == ["/healthz"]
    error_message = "Only the health check is open."
  }

  assert {
    condition = azapi_resource.auth.body.properties.identityProviders.azureActiveDirectory.validation.allowedAudiences == [
      "33333333-3333-3333-3333-333333333333", "api://33333333-3333-3333-3333-333333333333",
    ]
    error_message = "Tokens must be issued for the assistant's API application."
  }

  assert {
    condition     = azapi_resource.auth.body.properties.identityProviders.azureActiveDirectory.validation.defaultAuthorizationPolicy.allowedApplications == ["66666666-6666-6666-6666-666666666666"]
    error_message = "By default only the evaluation identity may call the API."
  }

  assert {
    condition     = azapi_resource.auth.body.properties.identityProviders.azureActiveDirectory.registration.openIdIssuer == "https://login.microsoftonline.com/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/v2.0"
    error_message = "Tokens are v2 tokens of this tenant."
  }

  assert {
    condition     = azurerm_container_app.assistant.ingress[0].allow_insecure_connections == false
    error_message = "HTTPS only."
  }
}

run "extra_clients_are_added_not_substituted" {
  variables {
    extra_allowed_clients = ["12121212-1212-1212-1212-121212121212"]
  }

  assert {
    condition     = azapi_resource.auth.body.properties.identityProviders.azureActiveDirectory.validation.defaultAuthorizationPolicy.allowedApplications == ["66666666-6666-6666-6666-666666666666", "12121212-1212-1212-1212-121212121212"]
    error_message = "Extra clients join the evaluation identity."
  }
}

run "app_is_ready_for_the_release_pattern" {
  assert {
    condition     = azurerm_container_app.assistant.revision_mode == "Multiple"
    error_message = "A release starts with no traffic: Multiple revision mode."
  }

  assert {
    condition     = azurerm_container_app.assistant.template[0].min_replicas == 0 && azurerm_container_app.assistant.template[0].max_replicas == 3
    error_message = "Scale to zero when idle, and a ceiling on replicas."
  }

  assert {
    condition = { for e in azurerm_container_app.assistant.template[0].container[0].env : e.name => e.value } == {
      AZURE_CLIENT_ID         = "88888888-8888-8888-8888-888888888888"
      AZURE_TOKEN_CREDENTIALS = "ManagedIdentityCredential"
      AZURE_OPENAI_ENDPOINT   = "https://assistant-x7k2.openai.azure.com/"
      CHAT_DEPLOYMENT         = "chat"
    }
    error_message = "The runtime signs in with its managed identity only, and calls the chat deployment."
  }

  assert {
    condition     = azurerm_container_app.assistant.registry[0].identity == azurerm_user_assigned_identity.runtime.id
    error_message = "Images are pulled with the runtime identity, not a password."
  }
}

run "roles_are_the_grantable_ones" {
  assert {
    condition = toset([
      azurerm_role_assignment.runtime_openai.role_definition_name,
      azurerm_role_assignment.runtime_acr_pull.role_definition_name,
      azurerm_role_assignment.eval_openai.role_definition_name,
      azurerm_role_assignment.eval_project.role_definition_name,
      azurerm_role_assignment.deploy_acr_push.role_definition_name,
      azurerm_role_assignment.deploy_app.role_definition_name,
      azurerm_role_assignment.deploy_reader.role_definition_name,
      ]) == toset([
      "Cognitive Services OpenAI User", "Foundry User", "AcrPull", "AcrPush", "Container Apps Contributor", "Reader",
    ])
    error_message = "Every role here must be in the bootstrap's grantable_role_ids, or tf-apply cannot assign it."
  }

  assert {
    condition     = azurerm_role_assignment.deploy_app.scope == azurerm_container_app.assistant.id
    error_message = "The deploy identity can change this one container app, nothing else."
  }
}

run "outputs_are_the_pipeline_variables" {
  assert {
    condition = toset(keys(output.github_variables)) == toset([
      "AZURE_OPENAI_ENDPOINT", "AZURE_AI_PROJECT_ENDPOINT", "CHAT_DEPLOYMENT", "JUDGE_DEPLOYMENT",
      "JUDGE_IS_REASONING_MODEL", "CONTAINER_APP_NAME", "CONTAINER_APP_DEFAULT_DOMAIN", "ACR_LOGIN_SERVER",
    ])
    error_message = "github_variables must hold exactly what the pipeline reads (with the bootstrap's)."
  }

  assert {
    condition     = output.github_variables.AZURE_AI_PROJECT_ENDPOINT == "https://assistant-x7k2.services.ai.azure.com/api/projects/assistant"
    error_message = "The safety evaluators need the project endpoint."
  }

  assert {
    condition     = output.github_variables.JUDGE_IS_REASONING_MODEL == "true"
    error_message = "The default judge is a reasoning model."
  }
}

run "budget_start_must_be_a_first_of_month" {
  command = plan

  variables {
    budget = {
      amount         = 100
      start_date     = "2027-01-15T00:00:00Z"
      contact_emails = ["ops@example.com"]
    }
  }

  expect_failures = [var.budget]
}
