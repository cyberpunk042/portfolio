# Unit tests: `terraform test` from modules/landing-zone/. Mock providers
# stand in for Azure: no subscription or credentials are needed.
mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
    }
  }

  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-mock"
    }
  }

  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-staging"
    }
  }

  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-staging/subnets/mock"
    }
  }

  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/networkSecurityGroups/mock"
    }
  }

  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/privateDnsZones/mock"
    }
  }

  mock_resource "azurerm_nat_gateway" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/natGateways/ng-assistant-staging-runners"
    }
  }

  mock_resource "azurerm_public_ip" {
    defaults = {
      id         = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/publicIPAddresses/pip-assistant-staging-runners"
      ip_address = "203.0.113.10"
    }
  }

  mock_resource "azurerm_role_definition" {
    defaults = {
      role_definition_resource_id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/providers/Microsoft.Authorization/roleDefinitions/99999999-9999-9999-9999-999999999999"
    }
  }
}

mock_provider "azapi" {}

# GitHub returns the GitHubId as a tag of the created resource.
override_resource {
  target = azapi_resource.runner_network_settings
  values = {
    output = { tags = { GitHubId = "ABCDEF0123456789" } }
  }
}

variables {
  environment        = "staging"
  name               = "assistant"
  unique_suffix      = "k3x9"
  location           = "swedencentral"
  address_space      = "10.40.0.0/22"
  github_business_id = "123456"
  registry_id        = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ContainerRegistry/registries/crassistantk3x9"
  identities = {
    tf_plan  = "11111111-1111-1111-1111-111111111111"
    tf_apply = "22222222-2222-2222-2222-222222222222"
  }
  role_assignment_condition = "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})))"
}

run "the_network_is_split_as_documented" {
  assert {
    condition = (
      azurerm_subnet.this["apps"].address_prefixes == tolist(["10.40.0.0/24"]) &&
      azurerm_subnet.this["runners"].address_prefixes == tolist(["10.40.1.0/24"]) &&
      azurerm_subnet.this["endpoints"].address_prefixes == tolist(["10.40.2.0/25"]) &&
      azurerm_subnet.this["gateway"].address_prefixes == tolist(["10.40.2.128/25"])
    )
    error_message = "Subnet sizes must match the address_space description and README §3.2."
  }

  assert {
    condition = (
      one(azurerm_subnet.this["apps"].delegation).service_delegation[0].name == "Microsoft.App/environments" &&
      one(azurerm_subnet.this["runners"].delegation).service_delegation[0].name == "GitHub.Network/networkSettings" &&
      one(azurerm_subnet.this["gateway"].delegation).service_delegation[0].name == "Microsoft.Web/serverFarms" &&
      length(azurerm_subnet.this["endpoints"].delegation) == 0
    )
    error_message = "Each service's subnet is delegated to it; the endpoints subnet to none."
  }

  assert {
    condition     = alltrue([for s in azurerm_subnet.this : s.default_outbound_access_enabled == false])
    error_message = "Every subnet is private: no implicit outbound address."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 4
    error_message = "Every subnet has a network security group."
  }
}

run "runners_get_an_explicit_way_out_and_no_way_in" {
  assert {
    condition     = azurerm_subnet_nat_gateway_association.runners.subnet_id == azurerm_subnet.this["runners"].id
    error_message = "The runners' subnet goes out through the NAT gateway."
  }

  assert {
    condition = (
      azurerm_network_security_rule.this["runners-deny-inbound"].access == "Deny" &&
      azurerm_network_security_rule.this["runners-deny-inbound"].direction == "Inbound" &&
      azurerm_network_security_rule.this["runners-deny-inbound"].source_address_prefix == "*"
    )
    error_message = "No inbound connection reaches a runner."
  }

  assert {
    condition = (
      azapi_resource.runner_network_settings.type == "GitHub.Network/networkSettings@2024-04-02" &&
      azapi_resource.runner_network_settings.body.properties.subnetId == azurerm_subnet.this["runners"].id &&
      azapi_resource.runner_network_settings.body.properties.businessId == "123456"
    )
    error_message = "GitHub's network settings point at the runners' subnet, for this organisation."
  }

  assert {
    condition     = output.runner_network_settings_id == "ABCDEF0123456789"
    error_message = "The GitHubId is what GitHub needs for the network configuration."
  }
}

run "endpoints_accept_https_from_the_network_only" {
  assert {
    condition = (
      azurerm_network_security_rule.this["endpoints-https-from-network"].source_address_prefix == "VirtualNetwork" &&
      azurerm_network_security_rule.this["endpoints-https-from-network"].destination_port_range == "443" &&
      azurerm_network_security_rule.this["endpoints-deny-inbound"].priority > azurerm_network_security_rule.this["endpoints-https-from-network"].priority
    )
    error_message = "Private endpoints: HTTPS from the network, then everything else refused."
  }

  assert {
    condition     = azurerm_subnet.this["endpoints"].private_endpoint_network_policies == "Enabled"
    error_message = "Security group rules apply to private endpoints only with network policies enabled."
  }

  assert {
    condition = (
      azurerm_network_security_rule.this["gateway-key-vault"].direction == "Outbound" &&
      azurerm_network_security_rule.this["gateway-key-vault"].destination_address_prefix == "AzureKeyVault"
    )
    error_message = "API Management's Key Vault dependency is allowed explicitly."
  }
}

run "every_service_name_resolves_privately" {
  assert {
    condition = toset([for z in azurerm_private_dns_zone.this : z.name]) == toset([
      "privatelink.cognitiveservices.azure.com", "privatelink.openai.azure.com", "privatelink.services.ai.azure.com",
      "privatelink.search.windows.net", "privatelink.azure-api.net", "privatelink.azurecr.io",
    ])
    error_message = "One private DNS zone per service the environment reaches."
  }

  assert {
    condition     = alltrue([for l in azurerm_private_dns_zone_virtual_network_link.this : l.virtual_network_id == azurerm_virtual_network.this.id && l.registration_enabled == false])
    error_message = "Every zone is linked to the environment's network, without auto-registration."
  }

  assert {
    condition = (
      one(azurerm_private_endpoint.registry.private_service_connection).subresource_names == tolist(["registry"]) &&
      one(azurerm_private_endpoint.registry.private_service_connection).is_manual_connection == false
    )
    error_message = "The shared registry is reached through its own private endpoint here."
  }
}

run "guardrails_are_enforced_by_azure" {
  assert {
    condition = toset([for a in azurerm_subscription_policy_assignment.deny : a.policy_definition_id]) == toset([
      "/providers/Microsoft.Authorization/policyDefinitions/037eea7a-bd0a-46c5-9a66-03aea78705d3",
      "/providers/Microsoft.Authorization/policyDefinitions/71ef260a-8f18-47b7-abcb-62d0673d94dc",
      "/providers/Microsoft.Authorization/policyDefinitions/8b346db6-85af-419b-8557-92cee2c0f9bb",
    ])
    error_message = "The three built-in policies are assigned."
  }

  assert {
    condition     = alltrue([for a in azurerm_subscription_policy_assignment.deny : jsondecode(a.parameters).effect.value == "Deny" && a.enforce])
    error_message = "With the Deny effect, enforced."
  }
}

run "tf_apply_attaches_to_the_network_but_cannot_change_it" {
  assert {
    condition = toset(one(azurerm_role_definition.network_joiner.permissions).actions) == toset([
      "Microsoft.Network/virtualNetworks/subnets/join/action",
      "Microsoft.Network/virtualNetworks/join/action",
      "Microsoft.Network/privateDnsZones/join/action",
    ])
    error_message = "The joiner role holds join actions only."
  }

  assert {
    condition = alltrue([
      for a in [azurerm_role_assignment.tf_apply_network_reader, azurerm_role_assignment.tf_apply_network_joiner] :
      a.principal_id == "22222222-2222-2222-2222-222222222222" && a.scope == azurerm_resource_group.network.id
    ]) && azurerm_role_assignment.tf_apply_network_reader.role_definition_name == "Reader"
    error_message = "On the network group, tf-apply reads and joins: no Contributor."
  }

  assert {
    condition = (
      azurerm_role_assignment.tf_apply_contributor.scope == azurerm_resource_group.environment.id &&
      azurerm_role_assignment.tf_apply_rbac.condition_version == "2.0" &&
      azurerm_role_assignment.tf_apply_rbac.condition == var.role_assignment_condition
    )
    error_message = "tf-apply manages the environment group, and grants only the listed roles there."
  }

  assert {
    condition     = alltrue([for a in azurerm_role_assignment.tf_plan_reader : a.role_definition_name == "Reader"])
    error_message = "tf-plan only reads."
  }
}

run "address_space_must_be_a_22" {
  command = plan

  variables {
    address_space = "10.40.0.0/16"
  }

  expect_failures = [var.address_space]
}

run "policies_can_be_left_off_in_a_shared_subscription" {
  command = plan

  variables {
    deny_policies = false
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.deny) == 0
    error_message = "deny_policies = false assigns none."
  }
}
