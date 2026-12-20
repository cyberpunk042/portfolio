# Unit tests: `terraform test` from this root. Mock providers
# stand in for Azure; the identities, group and registry the bootstrap
# created are overridden with well-formed values.
mock_provider "azurerm" {
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.OperationalInsights/workspaces/log-assistant-staging"
    }
  }

  mock_resource "azurerm_application_insights" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.Insights/components/appi-assistant-staging"
    }
  }

  mock_resource "azurerm_cognitive_account" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.CognitiveServices/accounts/ais-assistant-staging-k3x9"
    }
  }

  mock_resource "azurerm_cognitive_account_project" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.CognitiveServices/accounts/ais-assistant-staging-k3x9/projects/assistant"
    }
  }

  mock_resource "azurerm_search_service" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.Search/searchServices/srch-assistant-staging-k3x9"
    }
  }

  mock_resource "azurerm_container_app_environment" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.App/managedEnvironments/cae-assistant-staging"
    }
  }

  mock_resource "azurerm_api_management_logger" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.ApiManagement/service/apim-assistant-staging-k3x9/loggers/insights"
    }
  }

  mock_resource "azurerm_api_management" {
    defaults = {
      id          = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.ApiManagement/service/apim-assistant-staging-k3x9"
      gateway_url = "https://apim-assistant-staging-k3x9.azure-api.net"
      # Mock defaults for a nested block apply to each of its elements.
      identity = {
        principal_id = "66666666-6666-6666-6666-666666666666"
        tenant_id    = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
      }
    }
  }

  mock_resource "azurerm_container_app" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.App/containerApps/ca-assistant-staging"
    }
  }
}

mock_provider "azapi" {}

override_data {
  target = module.environment.data.azurerm_resource_group.this
  values = {
    id       = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging"
    location = "swedencentral"
  }
}

override_data {
  target = module.environment.data.azurerm_user_assigned_identity.this["runtime"]
  values = {
    id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-app-staging"
    principal_id = "11111111-1111-1111-1111-111111111111"
    client_id    = "a1a1a1a1-0000-0000-0000-000000000001"
  }
}

override_data {
  target = module.environment.data.azurerm_user_assigned_identity.this["ci"]
  values = {
    id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-ci-staging"
    principal_id = "22222222-2222-2222-2222-222222222222"
    client_id    = "c1c1c1c1-0000-0000-0000-000000000002"
  }
}

override_data {
  target = module.environment.data.azurerm_user_assigned_identity.this["deploy"]
  values = {
    id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-deploy-staging"
    principal_id = "33333333-3333-3333-3333-333333333333"
    client_id    = "d1d1d1d1-0000-0000-0000-000000000003"
  }
}

override_data {
  target = module.environment.data.azurerm_container_registry.shared
  values = {
    id           = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-shared/providers/Microsoft.ContainerRegistry/registries/crassistantk3x9"
    login_server = "crassistantk3x9.azurecr.io"
  }
}

variables {
  subscription_id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
  tenant_id       = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  name            = "assistant"
  unique_suffix   = "k3x9"
  api_client_id   = "44444444-4444-4444-4444-444444444444"
}

run "staging_names_match_the_bootstrap" {
  assert {
    condition     = output.gateway_url == "https://apim-assistant-staging-k3x9.azure-api.net/llm" && output.search_endpoint == "https://srch-assistant-staging-k3x9.search.windows.net"
    error_message = "The addresses must be the ones the bootstrap wrote into the staging GitHub environments."
  }
}

run "staging_is_small" {
  assert {
    condition     = module.environment.gateway_sku == "BasicV2_1" && module.environment.search_replicas == 1 && module.environment.min_replicas == 0
    error_message = "Staging: Basic v2 gateway, one search replica, scale to zero."
  }
}
