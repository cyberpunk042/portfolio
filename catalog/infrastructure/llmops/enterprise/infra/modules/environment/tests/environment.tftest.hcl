# Unit tests: `terraform test` from modules/environment/. Mock providers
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
      id                = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.App/managedEnvironments/cae-assistant-staging"
      default_domain    = "happy-river-1234abcd.swedencentral.azurecontainerapps.io"
      static_ip_address = "10.40.0.250"
    }
  }

  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging/providers/Microsoft.Network/privateDnsZones/happy-river-1234abcd.swedencentral.azurecontainerapps.io"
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
  target = data.azurerm_resource_group.this
  values = {
    id       = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging"
    location = "swedencentral"
  }
}

# The landing zone's network, read by name.
override_data {
  target = data.azurerm_virtual_network.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-staging"
  }
}

override_data {
  target = data.azurerm_subnet.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/virtualNetworks/vnet-assistant-staging/subnets/mock"
  }
}

override_data {
  target = data.azurerm_private_dns_zone.this
  values = {
    id = "/subscriptions/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/resourceGroups/rg-assistant-staging-network/providers/Microsoft.Network/privateDnsZones/mock"
  }
}

variables {
  shared = {
    identities = {
      runtime = {
        id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-app-staging"
        principal_id = "11111111-1111-1111-1111-111111111111"
        client_id    = "a1a1a1a1-0000-0000-0000-000000000001"
      }
      ci = {
        id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-ci-staging"
        principal_id = "22222222-2222-2222-2222-222222222222"
        client_id    = "c1c1c1c1-0000-0000-0000-000000000002"
      }
      deploy = {
        id           = "/subscriptions/cccccccc-cccc-cccc-cccc-cccccccccccc/resourceGroups/rg-assistant-shared/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-assistant-deploy-staging"
        principal_id = "33333333-3333-3333-3333-333333333333"
        client_id    = "d1d1d1d1-0000-0000-0000-000000000003"
      }
    }
    registry_login_server = "crassistantk3x9.azurecr.io"
  }
  environment   = "staging"
  name          = "assistant"
  unique_suffix = "k3x9"
  tenant_id     = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
  api_client_id = "44444444-4444-4444-4444-444444444444"
  gateway = {
    sku             = "StandardV2_1"
    publisher_name  = "Acme"
    publisher_email = "platform@acme.example"
  }
  budget = {
    amount         = 300
    start_date     = "2027-01-01T00:00:00Z"
    contact_emails = ["platform@acme.example"]
  }
}

run "names_come_from_the_naming_module" {
  assert {
    condition = (
      azurerm_cognitive_account.foundry.name == "ais-assistant-staging-k3x9" &&
      azurerm_search_service.this.name == "srch-assistant-staging-k3x9" &&
      azurerm_api_management.this.name == "apim-assistant-staging-k3x9" &&
      azurerm_container_app.assistant.name == "ca-assistant-staging"
    )
    error_message = "Resource names must be the ones the bootstrap wrote into the GitHub variables."
  }

  assert {
    condition     = output.gateway_url == "https://apim-assistant-staging-k3x9.azure-api.net/llm"
    error_message = "The gateway URL must match the bootstrap's GATEWAY_URL."
  }
}

run "nothing_has_keys" {
  assert {
    condition = (
      azurerm_cognitive_account.foundry.local_auth_enabled == false &&
      azurerm_search_service.this.local_authentication_enabled == false &&
      azurerm_log_analytics_workspace.this.local_authentication_enabled == false &&
      azurerm_application_insights.this.local_authentication_enabled == false &&
      azurerm_api_management_api.llm.subscription_required == false
    )
    error_message = "Foundry, Search, the logs and the gateway accept Entra ID tokens only: no keys anywhere."
  }
}

run "the_gateway_policy_checks_counts_and_records" {
  assert {
    condition = (
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<validate-azure-ad-token tenant-id=\"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb\"") &&
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<application-id>a1a1a1a1-0000-0000-0000-000000000001</application-id>") &&
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<application-id>c1c1c1c1-0000-0000-0000-000000000002</application-id>") &&
      !strcontains(azurerm_api_management_api_policy.llm.xml_content, "d1d1d1d1-0000-0000-0000-000000000003")
    )
    error_message = "Only the app and the CI identity may call the models; the deploy identity may not."
  }

  assert {
    condition     = length(regexall("<llm-token-limit ", azurerm_api_management_api_policy.llm.xml_content)) == 3 && length(regexall("estimate-prompt-tokens=\"true\"", azurerm_api_management_api_policy.llm.xml_content)) == 3
    error_message = "Each caller class has its own token limit, estimated before the call."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, "tokens-per-minute=\"40000\" token-quota=\"20000000\"")
    error_message = "The app's limit comes from var.token_limits.app."
  }

  assert {
    condition = (
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<llm-emit-token-metric") &&
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<authentication-managed-identity resource=\"https://cognitiveservices.azure.com\" />") &&
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "<set-header name=\"api-key\" exists-action=\"delete\" />")
    )
    error_message = "The gateway records usage, drops any key and calls Foundry with its own identity."
  }

  assert {
    condition     = toset([for o in azurerm_api_management_api_operation.this : o.url_template]) == toset(["/openai/v1/chat/completions", "/openai/v1/embeddings", "/openai/deployments/{deployment-id}/chat/completions"])
    error_message = "Only the routes the assistant and the evaluation use."
  }
}

run "gateway_logs_no_content" {
  assert {
    condition = (
      azurerm_api_management_api_diagnostic.insights.metrics_enabled == true &&
      azurerm_api_management_api_diagnostic.insights.log_client_ip == false &&
      azurerm_api_management_api_diagnostic.insights.frontend_request[0].body_bytes == 0 &&
      azurerm_api_management_api_diagnostic.insights.backend_response[0].body_bytes == 0
    )
    error_message = "Token metrics on; no prompt, no answer, no client IP in the gateway's logs."
  }
}

run "only_the_gateway_reaches_foundry" {
  assert {
    condition     = azurerm_role_assignment.gateway_openai.principal_id == "66666666-6666-6666-6666-666666666666"
    error_message = "The gateway's identity holds OpenAI User on Foundry."
  }

  assert {
    condition = alltrue([
      for a in concat([azurerm_role_assignment.runtime_search, azurerm_role_assignment.deploy_app, azurerm_role_assignment.deploy_reader], values(azurerm_role_assignment.ci)) :
      a.scope != azurerm_cognitive_account.foundry.id
    ])
    error_message = "No identity but the gateway's has a role on the Foundry account."
  }

  assert {
    condition     = azurerm_role_assignment.runtime_search.role_definition_name == "Search Index Data Reader"
    error_message = "The app reads indexes and never writes them."
  }
}

run "every_role_is_grantable" {
  # The bootstrap's default grantable_role_ids, by name. A role outside this
  # list would fail at apply time, refused by the condition on tf-apply.
  assert {
    condition = length(setsubtract(
      toset(concat(
        [for a in values(azurerm_role_assignment.ci) : a.role_definition_name],
        [azurerm_role_assignment.gateway_openai.role_definition_name, azurerm_role_assignment.gateway_metrics.role_definition_name, azurerm_role_assignment.gateway_content_safety.role_definition_name,
        azurerm_role_assignment.runtime_search.role_definition_name, azurerm_role_assignment.deploy_app.role_definition_name, azurerm_role_assignment.deploy_reader.role_definition_name],
      )),
      toset(["Cognitive Services OpenAI User", "Cognitive Services User", "Foundry User", "Search Index Data Reader", "Search Index Data Contributor", "Search Service Contributor", "Container Apps Contributor", "Log Analytics Reader", "Monitoring Metrics Publisher", "Reader"]),
    )) == 0
    error_message = "Every role assigned here must be in the bootstrap's grantable_role_ids."
  }
}

run "content_filter_and_deployments" {
  assert {
    condition     = azurerm_cognitive_deployment.this["chat"].rai_policy_name == "assistant" && azurerm_cognitive_deployment.this["judge"].rai_policy_name == "Microsoft.DefaultV2"
    error_message = "The assistant answers under its own filter; the judge under Microsoft's default."
  }

  assert {
    condition     = alltrue([for d in azurerm_cognitive_deployment.this : d.version_upgrade_option == "NoAutoUpgrade"])
    error_message = "No deployment changes model version without a pull request."
  }

  assert {
    condition = alltrue([for name in ["Jailbreak", "Indirect Attack"] :
      anytrue([for f in azurerm_cognitive_account_rai_policy.assistant.content_filter : f.name == name && f.source == "Prompt" && f.block_enabled && f.filter_enabled])
    ])
    error_message = "Jailbreaks and indirect attacks (instructions planted in retrieved documents) are blocked on the prompt."
  }

  assert {
    condition     = length([for f in azurerm_cognitive_account_rai_policy.assistant.content_filter : f if f.severity_threshold == "Medium" && f.block_enabled]) == 8
    error_message = "The four harm categories are blocked from Medium on both the prompt and the completion."
  }
}

run "console_logs_reach_the_workspace_without_keys" {
  assert {
    condition     = azurerm_container_app_environment.this.logs_destination == "azure-monitor"
    error_message = "The legacy log-analytics destination needs the workspace's shared key, which is off."
  }

  assert {
    condition = (
      azurerm_monitor_diagnostic_setting.environment_logs.log_analytics_destination_type == "Dedicated" &&
      contains([for l in azurerm_monitor_diagnostic_setting.environment_logs.enabled_log : l.category], "ContainerAppConsoleLogs")
    )
    error_message = "Console logs go to the resource-specific ContainerAppConsoleLogs table the trace evaluation queries."
  }
}

run "release_settings_belong_to_the_pipeline" {
  assert {
    condition     = azurerm_container_app.assistant.revision_mode == "Multiple"
    error_message = "Releases need multiple revisions: candidate with no traffic, then promotion."
  }

  assert {
    condition     = jsondecode(jsonencode(azapi_resource.auth.body)).properties.identityProviders.azureActiveDirectory.validation.defaultAuthorizationPolicy.allowedApplications == ["c1c1c1c1-0000-0000-0000-000000000002"]
    error_message = "Only this environment's CI identity may call the assistant's API by default."
  }
}

run "gateway_without_network_integration_is_refused" {
  command = plan

  variables {
    gateway = { sku = "BasicV2_1", publisher_name = "Acme", publisher_email = "platform@acme.example" }
  }

  expect_failures = [var.gateway]
}

run "nothing_is_public" {
  assert {
    condition = (
      azurerm_cognitive_account.foundry.public_network_access_enabled == false &&
      one(azurerm_cognitive_account.foundry.network_acls).default_action == "Deny" &&
      azurerm_cognitive_account.content_safety.public_network_access_enabled == false &&
      azurerm_search_service.this.public_network_access_enabled == false &&
      azurerm_api_management.this.public_network_access_enabled == false
    )
    error_message = "Foundry, Content Safety, Search and the gateway have public network access disabled."
  }

  assert {
    condition = (
      azurerm_container_app_environment.this.internal_load_balancer_enabled == true &&
      azurerm_container_app_environment.this.public_network_access == "Disabled" &&
      azurerm_container_app_environment.this.infrastructure_subnet_id != null
    )
    error_message = "The app runs in an internal environment in the network, with no public address."
  }

  assert {
    condition     = azurerm_cognitive_account.content_safety.local_auth_enabled == false
    error_message = "Content Safety has no keys either."
  }
}

run "every_service_has_a_private_endpoint" {
  assert {
    condition = {
      for k, e in azurerm_private_endpoint.this : k => one(e.private_service_connection).subresource_names[0]
      } == {
      foundry          = "account"
      "content-safety" = "account"
      search           = "searchService"
      gateway          = "Gateway"
    }
    error_message = "Each service is reached through its own private endpoint, on the right sub-resource."
  }

  assert {
    condition     = length(one(azurerm_private_endpoint.this["foundry"].private_dns_zone_group).private_dns_zone_ids) == 3
    error_message = "Foundry's three host names (cognitiveservices, openai, services.ai) resolve privately."
  }

  assert {
    condition = (
      azurerm_api_management.this.virtual_network_type == "External" &&
      length(azurerm_api_management.this.virtual_network_configuration) == 1
    )
    error_message = "The gateway reaches Foundry and Content Safety through the network (Standard v2 integration)."
  }

  assert {
    condition = (
      azurerm_private_dns_zone.apps.name == "happy-river-1234abcd.swedencentral.azurecontainerapps.io" &&
      toset([for r in azurerm_private_dns_a_record.apps : r.name]) == toset(["*", "@"]) &&
      alltrue([for r in azurerm_private_dns_a_record.apps : r.records == toset(["10.40.0.250"])])
    )
    error_message = "Every app and revision label of the environment resolves to its private address."
  }
}

run "the_gateway_screens_with_content_safety" {
  assert {
    condition = (
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "https://cs-assistant-staging-k3x9.cognitiveservices.azure.com/contentsafety/text:shieldPrompt?api-version=2024-09-01") &&
      strcontains(azurerm_api_management_api_policy.llm.xml_content, "https://cs-assistant-staging-k3x9.cognitiveservices.azure.com/contentsafety/text:analyze?api-version=2023-10-01")
    )
    error_message = "Prompt Shields and the harm categories, on this environment's Content Safety."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, "new [] { \"chat\", \"chat-candidate\" }.Contains")
    error_message = "The deployments that answer users are screened; the judge and the embeddings are not."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, "\"innererror\":{\"code\":\"GatewayContentSafety\"}")
    error_message = "A refusal has the content_filter shape, with the inner code the assistant recognises (pipeline model.py)."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, "\"unavailable\"") && strcontains(azurerm_api_management_api_policy.llm.xml_content, "<set-status code=\"503\"")
    error_message = "If Content Safety does not answer, the call is refused, never sent unscreened."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, "new JProperty(\"text\", (string)input[\"text\"])")
    error_message = "The harm categories read the whole user message, wherever a text sits in it."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.llm.xml_content, ">= 4) { return \"blocked\"; }")
    error_message = "The harm threshold comes from var.content_safety (Medium by default)."
  }

  assert {
    condition = (
      azurerm_role_assignment.gateway_content_safety.principal_id == "66666666-6666-6666-6666-666666666666" &&
      azurerm_role_assignment.gateway_content_safety.scope == azurerm_cognitive_account.content_safety.id
    )
    error_message = "Only the gateway's identity calls Content Safety."
  }

  assert {
    condition     = index(split("\n", azurerm_api_management_api_policy.llm.xml_content), [for l in split("\n", azurerm_api_management_api_policy.llm.xml_content) : l if strcontains(l, "text:shieldPrompt")][0]) < index(split("\n", azurerm_api_management_api_policy.llm.xml_content), [for l in split("\n", azurerm_api_management_api_policy.llm.xml_content) : l if strcontains(l, "<llm-token-limit ")][0])
    error_message = "Screening happens before a single token is counted or sent."
  }
}

run "no_candidate_model_by_default" {
  assert {
    condition     = !contains(keys(azurerm_cognitive_deployment.this), "chat_candidate")
    error_message = "chat-candidate exists only while an upgrade is compared."
  }
}

run "a_candidate_model_answers_under_the_same_filter" {
  variables {
    chat_candidate = { name = "gpt-5-mini", version = "2026-10-01", capacity = 50 }
  }

  assert {
    condition = (
      azurerm_cognitive_deployment.this["chat_candidate"].name == "chat-candidate" &&
      azurerm_cognitive_deployment.this["chat_candidate"].rai_policy_name == "assistant" &&
      azurerm_cognitive_deployment.this["chat_candidate"].version_upgrade_option == "NoAutoUpgrade"
    )
    error_message = "The candidate is deployed as chat-candidate, under the assistant's filter, pinned."
  }
}

run "no_candidate_model_in_production" {
  command = plan

  variables {
    environment    = "production"
    chat_candidate = { name = "gpt-5-mini", version = "2026-10-01", capacity = 50 }
  }

  expect_failures = [var.chat_candidate]
}

run "the_first_apply_may_keep_the_gateway_public" {
  command = plan

  variables {
    gateway = { sku = "StandardV2_1", publisher_name = "Acme", publisher_email = "platform@acme.example", public_network_access = true }
  }

  assert {
    condition     = azurerm_api_management.this.public_network_access_enabled == true
    error_message = "The gateway's public endpoint is on only when asked, for the first apply."
  }
}

run "logs_are_not_kept_forever" {
  command = plan

  variables {
    log_retention_days = 365
  }

  expect_failures = [var.log_retention_days]
}

run "embedding_model_matches_the_index_config" {
  command = plan

  variables {
    models = {
      chat      = { name = "gpt-5-mini", version = "2025-08-07", capacity = 50 }
      judge     = { name = "gpt-5.1", version = "2025-11-13", capacity = 50 }
      embedding = { name = "text-embedding-3-large", version = "1", capacity = 50 }
    }
  }

  expect_failures = [var.models]
}
