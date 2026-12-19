# The resource providers the stack uses, registered once by an administrator.
# Registration is subscription-wide, so it lives here and not in the
# environments, whose identities have no subscription-level rights.
locals {
  resource_providers = toset([
    "Microsoft.ApiManagement",       # the AI gateway
    "Microsoft.App",                 # Container Apps
    "Microsoft.CognitiveServices",   # Foundry resource, project, deployments, content filters
    "Microsoft.Consumption",         # budgets
    "Microsoft.ContainerRegistry",   # registry
    "Microsoft.Insights",            # Application Insights (the gateway's token metrics)
    "Microsoft.ManagedIdentity",     # user-assigned identities
    "Microsoft.OperationalInsights", # Log Analytics
    "Microsoft.Search",              # Azure AI Search
    "Microsoft.Storage",             # Terraform state
  ])
}

resource "azurerm_resource_provider_registration" "this" {
  for_each = local.resource_providers
  name     = each.value
}
