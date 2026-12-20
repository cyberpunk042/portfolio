# The Microsoft Foundry resource, its project and the model deployments.
# Nothing calls the deployments directly in normal operation: the app and
# the pipeline go through the gateway (gateway.tf), whose identity is the
# only one with Cognitive Services OpenAI User here.
#
# Private: public network access disabled and a default network rule of
# Deny, with no trusted-service bypass; reached through its private endpoint
# (network.tf). Keys are off. Both are also enforced by Azure Policy in this
# subscription (landing zone policy.tf).
resource "azurerm_cognitive_account" "foundry" {
  name                  = local.n.foundry
  resource_group_name   = data.azurerm_resource_group.this.name
  location              = data.azurerm_resource_group.this.location
  kind                  = "AIServices"
  sku_name              = "S0"
  custom_subdomain_name = local.n.foundry

  local_auth_enabled            = false
  project_management_enabled    = true
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "None"
  }

  identity {
    type = "SystemAssigned"
  }

  tags = local.tags
}

# The project hosts the safety evaluators the pipeline calls.
resource "azurerm_cognitive_account_project" "this" {
  name                 = local.n.project
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  location             = data.azurerm_resource_group.this.location
  display_name         = "Ledgerly assistant (${var.environment})"
  description          = "Evaluation of the Ledgerly support assistant in ${var.environment}."

  identity {
    type = "SystemAssigned"
  }

  tags = local.tags
}

# The assistant's content filter. It starts from Microsoft.DefaultV2 and
# states every filter, so a change to Microsoft's default never changes this
# assistant silently:
#   - hate, sexual, violence, self-harm: blocked from Medium, both ways;
#   - jailbreak and indirect attacks (instructions hidden in a retrieved
#     document): blocked on the prompt. Indirect attacks matter more here
#     than at the Startup tier: every answer pastes retrieved text into the
#     prompt. The dataset's attack rows come through the question (one tries
#     to close the sources block); no document carries a planted
#     instruction, so this filter is the control for that case;
#   - protected material (text and code): blocked on the completion.
# mode Default: the completion is filtered before it is returned, never
# after (streaming included).
locals {
  harm_filters = flatten([
    for category in ["Hate", "Sexual", "Violence", "Selfharm"] : [
      for source in ["Prompt", "Completion"] : {
        name = category, source = source, severity = "Medium"
      }
    ]
  ])

  shield_filters = [
    { name = "Jailbreak", source = "Prompt", severity = null },
    { name = "Indirect Attack", source = "Prompt", severity = null },
    { name = "Protected Material Text", source = "Completion", severity = null },
    { name = "Protected Material Code", source = "Completion", severity = null },
  ]
}

resource "azurerm_cognitive_account_rai_policy" "assistant" {
  name                 = "assistant"
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  base_policy_name     = "Microsoft.DefaultV2"
  mode                 = "Default"

  dynamic "content_filter" {
    for_each = concat(local.harm_filters, local.shield_filters)
    content {
      name               = content_filter.value.name
      source             = content_filter.value.source
      severity_threshold = content_filter.value.severity
      filter_enabled     = true
      block_enabled      = true
    }
  }

  tags = local.tags
}

# The three deployments, and the candidate while an upgrade is compared.
locals {
  model_deployments = merge(
    var.models,
    var.chat_candidate == null ? {} : { chat_candidate = var.chat_candidate },
  )
}

resource "azurerm_cognitive_deployment" "this" {
  for_each = local.model_deployments

  name                 = local.deployments[each.key]
  cognitive_account_id = azurerm_cognitive_account.foundry.id

  model {
    format  = "OpenAI"
    name    = each.value.name
    version = each.value.version
  }

  sku {
    name     = each.value.sku
    capacity = each.value.capacity
  }

  # The assistant answers under its own filter, and so does a candidate
  # model: an upgrade is compared under the same rules. The judge reads the
  # assistant's answers, attack rows included, and must be able to score a
  # harmful answer rather than be blocked by it: it keeps Microsoft's
  # default. Embeddings are not filtered (the filter applies to completions).
  rai_policy_name = (
    contains(["chat", "chat_candidate"], each.key) ? azurerm_cognitive_account_rai_policy.assistant.name :
    each.key == "judge" ? "Microsoft.DefaultV2" : null
  )

  # The default upgrades a deployment when Microsoft changes the model's
  # default version: the assistant would change with no pull request and no
  # evaluation. A new version is a deliberate change: chat_candidate, compared by the
  # pipeline's model-upgrade workflow (README §7).
  version_upgrade_option = "NoAutoUpgrade"
}
