package main_test

import rego.v1

import data.main

# A plan with one resource change.
plan(type, actions, after) := {"resource_changes": [{
	"address": sprintf("%s.this", [type]),
	"mode": "managed",
	"type": type,
	"change": {"actions": actions, "after": after},
}]}

tags := {"managed-by": "terraform", "stack": "llmops-enterprise", "environment": "staging"}

account(public, local_auth) := {
	"public_network_access_enabled": public,
	"local_auth_enabled": local_auth,
	"tags": tags,
}

gateway(public, network) := {
	"public_network_access_enabled": public,
	"virtual_network_type": network,
	"tags": tags,
}

test_private_keyless_account_passes if {
	count(main.deny) == 0 with input as plan("azurerm_cognitive_account", ["create"], account(false, false))
}

test_public_account_is_denied if {
	some msg in main.deny with input as plan("azurerm_cognitive_account", ["create"], account(true, false))
	contains(msg, "public_network_access_enabled must be false")
}

test_account_with_keys_is_denied if {
	some msg in main.deny with input as plan("azurerm_cognitive_account", ["update"], account(false, true))
	contains(msg, "local_auth_enabled must be false")
}

test_a_deleted_resource_is_not_checked if {
	count(main.deny) == 0 with input as plan("azurerm_cognitive_account", ["delete"], null)
}

test_public_search_is_denied if {
	after := {"public_network_access_enabled": true, "local_authentication_enabled": false, "tags": tags}
	some msg in main.deny with input as plan("azurerm_search_service", ["create"], after)
	contains(msg, "private endpoints only")
}

test_public_gateway_is_a_warning_not_a_denial if {
	input_plan := plan("azurerm_api_management", ["create"], gateway(true, "External"))
	count(main.deny) == 0 with input as input_plan
	some msg in main.warn with input as input_plan
	contains(msg, "first apply only")
}

test_private_gateway_has_no_warning if {
	count(main.warn) == 0 with input as plan("azurerm_api_management", ["update"], gateway(false, "External"))
}

test_gateway_outside_the_network_is_denied if {
	some msg in main.deny with input as plan("azurerm_api_management", ["create"], gateway(false, "None"))
	contains(msg, "virtual_network_type External")
}

test_external_app_environment_is_denied if {
	after := {"internal_load_balancer_enabled": false, "public_network_access": "Enabled", "tags": tags}
	some msg in main.deny with input as plan("azurerm_container_app_environment", ["create"], after)
	contains(msg, "must be internal")
}

test_internal_app_environment_passes if {
	after := {"internal_load_balancer_enabled": true, "public_network_access": "Disabled", "tags": tags}
	count(main.deny) == 0 with input as plan("azurerm_container_app_environment", ["create"], after)
}

test_auto_upgrading_model_is_denied if {
	some msg in main.deny with input as plan("azurerm_cognitive_deployment", ["create"], {"version_upgrade_option": "OnceNewDefaultVersionAvailable"})
	contains(msg, "NoAutoUpgrade")
}

test_owner_grant_is_denied if {
	some msg in main.deny with input as plan("azurerm_role_assignment", ["create"], {"role_definition_name": "Owner"})
	contains(msg, "may not grant Owner")
}

test_listed_role_passes if {
	count(main.deny) == 0 with input as plan("azurerm_role_assignment", ["create"], {"role_definition_name": "Search Index Data Reader"})
}

test_keyed_api_is_denied if {
	some msg in main.deny with input as plan("azurerm_api_management_api", ["create"], {"subscription_required": true})
	contains(msg, "subscription keys")
}

test_plain_http_app_is_denied if {
	after := {"ingress": [{"allow_insecure_connections": true}], "tags": tags}
	some msg in main.deny with input as plan("azurerm_container_app", ["create"], after)
	contains(msg, "plain HTTP")
}

test_untagged_service_is_denied if {
	after := {"public_network_access_enabled": false, "local_auth_enabled": false, "tags": {}}
	some msg in main.deny with input as plan("azurerm_cognitive_account", ["create"], after)
	contains(msg, "stack=llmops-enterprise")
}
