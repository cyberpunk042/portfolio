# Unit tests: `terraform test` from this root. Mock providers
# stand in for Azure; the identities, group and registry the bootstrap
# created are overridden with well-formed values.
mock_provider "azurerm" {
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.OperationalInsights/workspaces/log-assistant-production"
    }
  }

  mock_resource "azurerm_application_insights" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.Insights/components/appi-assistant-production"
    }
  }

  mock_resource "azurerm_cognitive_account" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.CognitiveServices/accounts/ais-assistant-production-k3x9"
    }
  }

  mock_resource "azurerm_cognitive_account_project" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.CognitiveServices/accounts/ais-assistant-production-k3x9/projects/assistant"
    }
  }

  mock_resource "azurerm_search_service" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.Search/searchServices/srch-assistant-production-k3x9"
    }
  }

  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.Network/privateDnsZones/env.swedencentral.azurecontainerapps.io"
    }
  }

  mock_resource "azurerm_container_app_environment" {
    defaults = {
      default_domain    = "env.swedencentral.azurecontainerapps.io"
      static_ip_address = "10.40.0.250"
      id                = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.App/managedEnvironments/cae-assistant-production"
    }
  }

  mock_resource "azurerm_api_management_logger" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.ApiManagement/service/apim-assistant-production-k3x9/loggers/insights"
    }
  }

  mock_resource "azurerm_api_management" {
    defaults = {
      id          = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.ApiManagement/service/apim-assistant-production-k3x9"
      gateway_url = "https://apim-assistant-production-k3x9.azure-api.net"
      # Mock defaults for a nested block apply to each of its elements.
      identity = {
        principal_id = "66666666-6666-6666-6666-666666666666"
        tenant_id    = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
      }
    }
  }

  mock_resource "azurerm_container_app" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production/providers/Microsoft.App/containerApps/ca-assistant-production"
    }
  }
}

mock_provider "azapi" {}

# The shared subscription's identities and registry (the bootstrap's).
mock_provider "azurerm" {
  alias = "shared"
}

override_data {
  target = data.azurerm_user_assigned_identity.shared["runtime"]
  values = {
    id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-app-production"
    principal_id = "11111111-1111-1111-1111-111111111111"
    client_id    = "a1a1a1a1-0000-0000-0000-000000000001"
  }
}

override_data {
  target = data.azurerm_user_assigned_identity.shared["ci"]
  values = {
    id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-ci-production"
    principal_id = "22222222-2222-2222-2222-222222222222"
    client_id    = "c1c1c1c1-0000-0000-0000-000000000002"
  }
}

override_data {
  target = data.azurerm_user_assigned_identity.shared["deploy"]
  values = {
    id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-deploy-production"
    principal_id = "33333333-3333-3333-3333-333333333333"
    client_id    = "d1d1d1d1-0000-0000-0000-000000000003"
  }
}

override_data {
  target = data.azurerm_container_registry.shared
  values = {
    login_server = "crassistantk3x9.azurecr.io"
  }
}

# The environment's group and its landing zone's network.
override_data {
  target = module.environment.data.azurerm_resource_group.this
  values = {
    id       = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production"
    location = "swedencentral"
  }
}

override_data {
  target = module.environment.data.azurerm_virtual_network.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-production"
  }
}

override_data {
  target = module.environment.data.azurerm_subnet.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-production/subnets/mock"
  }
}

override_data {
  target = module.environment.data.azurerm_private_dns_zone.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-production-network/providers/Microsoft.Network/privateDnsZones/mock"
  }
}

variables {
  subscription_id        = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
  shared_subscription_id = "cccccccc-cccc-cccc-cccc-cccccccccccc"
  tenant_id              = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  name                   = "assistant"
  unique_suffix          = "k3x9"
  api_client_id          = "44444444-4444-4444-4444-444444444444"
}

run "production_names_match_the_bootstrap" {
  assert {
    condition     = output.gateway_url == "https://apim-assistant-production-k3x9.azure-api.net/llm" && output.search_endpoint == "https://srch-assistant-production-k3x9.search.windows.net"
    error_message = "The addresses must be the ones the bootstrap wrote into the production GitHub environments."
  }
}

run "production_has_its_slas" {
  assert {
    condition     = module.environment.gateway_sku == "StandardV2_1" && module.environment.search_replicas >= 2 && module.environment.min_replicas >= 1
    error_message = "Production: Standard v2 gateway, at least two search replicas (read SLA), always one copy running."
  }

  assert {
    condition     = output.gateway_public_network_access == false && output.app_private_ip == "10.40.0.250"
    error_message = "Production's gateway and app answer on private addresses only."
  }
}
