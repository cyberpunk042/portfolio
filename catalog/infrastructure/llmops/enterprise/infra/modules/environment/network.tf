# Every service's private endpoint in the environment's network (the
# landing zone's snet-endpoints), registered in the private DNS zones the
# landing zone created: inside the network, each service's usual name
# resolves to its private address, so the code, the CLI and the pipeline use
# the same addresses as anywhere else.
#
#   service          sub-resource   DNS zones
#   Foundry          account        cognitiveservices, openai, services.ai
#   Content Safety   account        cognitiveservices
#   Azure AI Search  searchService  search.windows.net
#   API Management   Gateway        azure-api.net
#
# The registry's endpoint is the landing zone's; the Container Apps
# environment needs none (an internal environment has a private address in
# snet-apps, and its own zone, in app.tf).
locals {
  zone = { for k, z in data.azurerm_private_dns_zone.this : k => z.id }

  private_endpoints = {
    foundry = {
      resource    = azurerm_cognitive_account.foundry.id
      subresource = "account"
      zones       = [local.zone.cognitiveservices, local.zone.openai, local.zone.ai_services]
    }
    content-safety = {
      resource    = azurerm_cognitive_account.content_safety.id
      subresource = "account"
      zones       = [local.zone.cognitiveservices]
    }
    search = {
      resource    = azurerm_search_service.this.id
      subresource = "searchService"
      zones       = [local.zone.search]
    }
    gateway = {
      resource    = azurerm_api_management.this.id
      subresource = "Gateway"
      zones       = [local.zone.gateway]
    }
  }
}

resource "azurerm_private_endpoint" "this" {
  for_each = local.private_endpoints

  name                = "pe-${each.key}"
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  subnet_id           = data.azurerm_subnet.this["endpoints"].id
  tags                = local.tags

  private_service_connection {
    name                           = each.key
    private_connection_resource_id = each.value.resource
    subresource_names              = [each.value.subresource]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = each.key
    private_dns_zone_ids = each.value.zones
  }
}
