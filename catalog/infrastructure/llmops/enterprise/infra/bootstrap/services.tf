# The resource providers the shared subscription uses, registered once by an
# administrator. Registration is subscription-wide, so it lives here and not
# in the roots, whose identities have no subscription-level rights. The
# environments' subscriptions register theirs in modules/landing-zone.
locals {
  resource_providers = toset([
    "Microsoft.ContainerRegistry",   # registry
    "Microsoft.Insights",            # diagnostic settings (the state's access logs)
    "Microsoft.ManagedIdentity",     # user-assigned identities
    "Microsoft.OperationalInsights", # the state's audit workspace
    "Microsoft.Storage",             # Terraform state
  ])
}

resource "azurerm_resource_provider_registration" "this" {
  for_each = local.resource_providers
  name     = each.value
}
