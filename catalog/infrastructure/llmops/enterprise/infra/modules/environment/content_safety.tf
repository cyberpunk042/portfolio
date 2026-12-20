# Azure AI Content Safety: the gateway's own check before a screened model
# call (policies/llm.xml.tftpl). It is a second, independent layer in front
# of each deployment's content filter: it refuses an attack before any model
# token is spent, and it screens the retrieved sources as documents, which
# the filter sees only as part of the prompt.
#
# Called by the gateway's identity alone (Cognitive Services User, iam.tf),
# through its private endpoint (network.tf). No keys, no public access.
#
# Why a policy of send-request calls and not API Management's built-in
# llm-content-safety policy: that policy reaches Content Safety through an
# API Management backend whose credentials must be a managed identity, and
# neither azurerm 5.16 nor azapi's API Management schema can set a managed
# identity on a backend. send-request with authentication-managed-identity
# is generally available and does the same two calls (README §8).
resource "azurerm_cognitive_account" "content_safety" {
  name                  = local.n.content_safety
  resource_group_name   = data.azurerm_resource_group.this.name
  location              = data.azurerm_resource_group.this.location
  kind                  = "ContentSafety"
  sku_name              = "S0"
  custom_subdomain_name = local.n.content_safety

  local_auth_enabled            = false
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
  }

  tags = local.tags
}
