# Organisation rules on every Terraform plan of an environment root,
# evaluated by Conftest on `terraform show -json tfplan` before a plan can be
# applied (.github/workflows/_root.yml). TFLint and Trivy read the code;
# these read the plan: the values after variables, modules and defaults are
# resolved, which is what Azure will receive. Azure Policy enforces some of
# the same rules again at the API (landing zone policy.tf): a plan that
# breaks one fails here, before anyone approves it.
package main

import rego.v1

# Resources the plan creates or updates (their values after the change).
changed contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	some action in rc.change.actions
	action in {"create", "update"}
}

# 1. Nothing answers on the internet. The gateway is the one exception, and
# only as a warning: Azure refuses to create a Standard v2 gateway with its
# public endpoint already off, so a new environment's first apply keeps it
# on (README §6.4).
public_attribute := {
	"azurerm_cognitive_account": "public_network_access_enabled",
	"azurerm_search_service": "public_network_access_enabled",
}

deny contains msg if {
	some rc in changed
	attribute := public_attribute[rc.type]
	rc.change.after[attribute] != false
	msg := sprintf("%s: %s must be false (private endpoints only)", [rc.address, attribute])
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_container_app_environment"
	not internal_environment(rc.change.after)
	msg := sprintf("%s: the Container Apps environment must be internal, in the network, with public access Disabled", [rc.address])
}

internal_environment(after) if {
	after.internal_load_balancer_enabled == true
	after.public_network_access == "Disabled"
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_api_management"
	rc.change.after.virtual_network_type != "External"
	msg := sprintf("%s: the gateway must reach the models through the network (virtual_network_type External)", [rc.address])
}

warn contains msg if {
	some rc in changed
	rc.type == "azurerm_api_management"
	rc.change.after.public_network_access_enabled != false
	msg := sprintf("%s: the gateway's public endpoint is on; allowed for a new environment's first apply only (README §6.4)", [rc.address])
}

# 2. No keys: Entra ID tokens only.
local_auth_attribute := {
	"azurerm_cognitive_account": "local_auth_enabled",
	"azurerm_search_service": "local_authentication_enabled",
	"azurerm_log_analytics_workspace": "local_authentication_enabled",
	"azurerm_application_insights": "local_authentication_enabled",
}

deny contains msg if {
	some rc in changed
	attribute := local_auth_attribute[rc.type]
	rc.change.after[attribute] != false
	msg := sprintf("%s: %s must be false (Entra ID only)", [rc.address, attribute])
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_api_management_api"
	rc.change.after.subscription_required != false
	msg := sprintf("%s: the API must not require subscription keys (token validation only)", [rc.address])
}

# 3. A model never changes version without a pull request.
deny contains msg if {
	some rc in changed
	rc.type == "azurerm_cognitive_deployment"
	rc.change.after.version_upgrade_option != "NoAutoUpgrade"
	msg := sprintf("%s: version_upgrade_option must be NoAutoUpgrade", [rc.address])
}

# 4. An environment root never grants a role that would let anyone widen
# their rights (the bootstrap's condition refuses it too, at the API).
forbidden_roles := {
	"Owner",
	"Contributor",
	"User Access Administrator",
	"Role Based Access Control Administrator",
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_role_assignment"
	rc.change.after.role_definition_name in forbidden_roles
	msg := sprintf("%s: an environment may not grant %s", [rc.address, rc.change.after.role_definition_name])
}

# 5. The app is served over HTTPS only.
deny contains msg if {
	some rc in changed
	rc.type == "azurerm_container_app"
	some ingress in rc.change.after.ingress
	ingress.allow_insecure_connections != false
	msg := sprintf("%s: ingress must refuse plain HTTP (allow_insecure_connections = false)", [rc.address])
}

# 6. Every service says who manages it and which stack it belongs to.
tagged_types := {
	"azurerm_cognitive_account",
	"azurerm_search_service",
	"azurerm_api_management",
	"azurerm_container_app",
	"azurerm_container_app_environment",
	"azurerm_private_endpoint",
	"azurerm_log_analytics_workspace",
}

deny contains msg if {
	some rc in changed
	rc.type in tagged_types
	not stack_tags(rc.change.after)
	msg := sprintf("%s: tags must include managed-by=terraform and stack=llmops-enterprise", [rc.address])
}

stack_tags(after) if {
	after.tags["managed-by"] == "terraform"
	after.tags.stack == "llmops-enterprise"
}
