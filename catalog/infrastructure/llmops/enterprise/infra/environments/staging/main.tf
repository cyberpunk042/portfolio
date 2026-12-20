# Staging: the same shape as production, smaller. Every release goes here
# first, is evaluated on its own address, then promoted (pipeline README §3.4).

module "names" {
  source = "../../modules/naming"

  name          = var.name
  unique_suffix = var.unique_suffix
}

locals {
  n = module.names.environments["staging"]
}

# What this environment uses from the shared subscription, read with the
# "shared" provider: the bootstrap's identities and registry.
data "azurerm_user_assigned_identity" "shared" {
  provider = azurerm.shared
  for_each = {
    ci      = local.n.ci
    deploy  = local.n.deploy
    runtime = local.n.runtime
  }

  name                = each.value
  resource_group_name = module.names.shared_resource_group
}

data "azurerm_container_registry" "shared" {
  provider = azurerm.shared

  name                = module.names.registry
  resource_group_name = module.names.shared_resource_group
}

module "environment" {
  source = "../../modules/environment"

  shared = {
    identities = {
      for k, i in data.azurerm_user_assigned_identity.shared :
      k => { id = i.id, principal_id = i.principal_id, client_id = i.client_id }
    }
    registry_login_server = data.azurerm_container_registry.shared.login_server
  }

  environment   = "staging"
  name          = var.name
  unique_suffix = var.unique_suffix
  tenant_id     = var.tenant_id
  api_client_id = var.api_client_id

  # Standard v2, as production: Basic v2 has no virtual network
  # integration, and staging must be as private as production.
  # public_network_access: true for a new environment's first apply only
  # (README §6.4).
  gateway = {
    sku                   = "StandardV2_1"
    publisher_name        = "Acme"                  # EXAMPLE
    publisher_email       = "platform@acme.example" # EXAMPLE
    public_network_access = false
  }

  # A new chat model version under comparison (pipeline README §3.6), e.g.
  #   chat_candidate = { name = "gpt-5-mini", version = "<new version>", capacity = 50 }
  # Removed again when the upgrade is merged or abandoned.
  chat_candidate = null

  search = {
    sku             = "basic"
    replicas        = 1
    semantic_ranker = "free"
  }

  # Evaluation traffic only. At the pipeline's estimates (pipeline README
  # §3.9) a pull request costs about 2.5 million tokens and its release 2.2
  # million more, the weekly red team about 0.6 million: 100 million a month
  # is about 20 merged pull requests. Each run is also bounded by its own
  # 4.5 million budget. The app's share is the canaries' smoke rows and the
  # red team's attacks, which go through the app.
  token_limits = {
    app   = { per_minute = 20000, per_month = 5000000 }
    ci    = { per_minute = 60000, per_month = 100000000 }
    other = { per_minute = 5000, per_month = 500000 }
  }

  replicas = { min = 0, max = 2 }

  budget = {
    amount         = 300
    start_date     = "2027-01-01T00:00:00Z"    # EXAMPLE
    contact_emails = ["platform@acme.example"] # EXAMPLE
  }
}
