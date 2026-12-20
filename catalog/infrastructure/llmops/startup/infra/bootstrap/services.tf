# The resource providers the stack uses, registered once by an administrator.
# Registration is subscription-wide, so it lives here and not in the
# application stack, whose identity has no subscription-level rights.
locals {
  resource_providers = toset([
    "Microsoft.App",                 # Container Apps
    "Microsoft.CognitiveServices",   # Foundry resource, project, deployments
    "Microsoft.Consumption",         # budget
    "Microsoft.ContainerRegistry",   # registry
    "Microsoft.Insights",            # diagnostic settings (the app's logs, the state's access logs)
    "Microsoft.ManagedIdentity",     # user-assigned identities
    "Microsoft.OperationalInsights", # Log Analytics
    "Microsoft.Storage",             # Terraform state
  ])
}

resource "azurerm_resource_provider_registration" "this" {
  for_each = local.resource_providers
  name     = each.value
}
