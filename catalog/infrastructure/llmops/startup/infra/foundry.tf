# The Microsoft Foundry resource, its project and the two model deployments.

# Accepted: public network access. The endpoint accepts only Entra ID tokens
# (local_auth_enabled = false: there are no keys), and GitHub-hosted runners
# have no fixed addresses. Private endpoints are the Enterprise tier.
resource "azurerm_cognitive_account" "foundry" {
  name                  = "ais-${var.name}-${var.unique_suffix}"
  resource_group_name   = data.azurerm_resource_group.app.name
  location              = local.location
  kind                  = "AIServices"
  sku_name              = "S0"
  custom_subdomain_name = local.subdomain

  # Entra ID only. The evaluation identity's Foundry User role includes the
  # permission to list keys; with keys switched off, they open nothing
  # (README §4, and a test in tests/app.tftest.hcl).
  local_auth_enabled = false

  project_management_enabled    = true
  public_network_access_enabled = true

  identity {
    type = "SystemAssigned"
  }

  tags = local.tags
}

# The project hosts the safety evaluators the pipeline calls.
resource "azurerm_cognitive_account_project" "this" {
  name                 = local.project
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  location             = local.location
  display_name         = "Ledgerly assistant"
  description          = "Evaluation of the Ledgerly support assistant."

  identity {
    type = "SystemAssigned"
  }

  tags = local.tags
}

resource "azurerm_cognitive_deployment" "this" {
  for_each = {
    chat  = var.models.chat
    judge = var.models.judge
  }

  name                 = each.key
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

  # The default upgrades a deployment when Microsoft changes the model's
  # default version: the assistant would change with no pull request and no
  # evaluation. A new version is a deliberate change (README §7).
  version_upgrade_option = "NoAutoUpgrade"
}
