# Guardrails at subscription scope, enforced by Azure itself on every
# request, whoever sends it: the environment root, an administrator in the
# portal, or a future module. Built-in definitions, assigned with the Deny
# effect (their parameter, checked in Microsoft's published definitions):
#
#   ai-network      Azure AI Services and Search: public network access
#                   disabled, or a default network rule of Deny
#   ai-local-auth   Azure AI Services and Search: keys disabled
#   apps-network    Container Apps environments: in a virtual network
#
# The registry's equivalent is assigned in the shared subscription
# (bootstrap registry.tf).
locals {
  deny_policies = var.deny_policies ? {
    ai-network    = { id = "037eea7a-bd0a-46c5-9a66-03aea78705d3", reason = "AI Services and Search must not be reachable from the internet." }
    ai-local-auth = { id = "71ef260a-8f18-47b7-abcb-62d0673d94dc", reason = "AI Services and Search accept Entra ID only: keys must be disabled." }
    apps-network  = { id = "8b346db6-85af-419b-8557-92cee2c0f9bb", reason = "Container Apps environments must run in the environment's virtual network." }
  } : {}
}

resource "azurerm_subscription_policy_assignment" "deny" {
  for_each = local.deny_policies

  name                 = "${var.name}-${each.key}"
  display_name         = "${var.name} ${var.environment}: ${each.value.reason}"
  subscription_id      = data.azurerm_subscription.this.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${each.value.id}"
  enforce              = true

  parameters = jsonencode({
    effect = { value = "Deny" }
  })

  non_compliance_message {
    content = "${each.value.reason} (LLMOps Enterprise infrastructure README §4)"
  }
}
