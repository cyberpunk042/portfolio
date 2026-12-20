# One environment's landing zone, in its own subscription: the two resource
# groups, the network every service of the environment and the CI runners
# sit in, the registry's private endpoint, GitHub's network settings, the
# subscription's guardrails, and the roles of the Terraform identities.
#
# Applied by an administrator, from the bootstrap: the network is the
# environment's security boundary, so no CI identity can change it. The
# environment root (tf-apply-<env>) may only attach resources to it: join a
# subnet, link a private DNS zone (iam.tf).

module "names" {
  source = "../naming"

  name          = var.name
  unique_suffix = var.unique_suffix
}

locals {
  n     = module.names.environments[var.environment]
  zones = module.names.private_dns_zones
  tags  = merge(var.tags, { managed-by = "terraform", stack = "llmops-enterprise", environment = var.environment })
}

data "azurerm_subscription" "this" {}

# Registered explicitly, so what the subscription enables is reviewed.
locals {
  resource_providers = toset([
    "GitHub.Network",                # GitHub-hosted runners in this network
    "Microsoft.ApiManagement",       # the AI gateway
    "Microsoft.App",                 # Container Apps
    "Microsoft.CognitiveServices",   # Foundry, Content Safety
    "Microsoft.Consumption",         # budgets
    "Microsoft.Insights",            # Application Insights, diagnostic settings
    "Microsoft.Network",             # virtual network, private endpoints, DNS, NAT
    "Microsoft.OperationalInsights", # Log Analytics
    "Microsoft.Search",              # Azure AI Search
  ])
}

resource "azurerm_resource_provider_registration" "this" {
  for_each = local.resource_providers
  name     = each.value
}

# Everything the environment root creates; tf-apply-<env> manages it.
resource "azurerm_resource_group" "environment" {
  name     = local.n.resource_group
  location = var.location
  tags     = local.tags
}

# The network; administrators only.
resource "azurerm_resource_group" "network" {
  name     = local.n.network_group
  location = var.location
  tags     = local.tags
}
