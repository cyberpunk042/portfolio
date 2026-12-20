# The environment's virtual network. Every service of the environment has
# public network access disabled (the environment root, and the policies in
# policy.tf); this network is the only way to reach them.
#
# Every subnet is private (default_outbound_access_enabled = false): no
# machine gets Azure's implicit, unpredictable outbound address. What needs
# the internet has an explicit way out:
#   snet-runners   a NAT gateway with one static address (runners.tf)
#   snet-apps      Container Apps' own outbound address (a delegated subnet:
#                  the service manages its outbound access)
#   snet-gateway   API Management's own, likewise
#   snet-endpoints nothing: private endpoints only receive

resource "azurerm_virtual_network" "this" {
  name                = local.n.vnet
  resource_group_name = azurerm_resource_group.network.name
  location            = azurerm_resource_group.network.location
  address_space       = [var.address_space]
  tags                = local.tags

  depends_on = [azurerm_resource_provider_registration.this]
}

locals {
  subnet_names = module.names.subnets

  # Sizes: README §3.2. Container Apps needs at least a /27 for workload
  # profiles; API Management v2 at least a /27; GitHub one address per
  # concurrent job, plus Azure's five reserved addresses.
  subnets = {
    apps      = { prefix = cidrsubnet(var.address_space, 2, 0), delegation = "Microsoft.App/environments" }
    runners   = { prefix = cidrsubnet(var.address_space, 2, 1), delegation = "GitHub.Network/networkSettings" }
    endpoints = { prefix = cidrsubnet(var.address_space, 3, 4), delegation = null }
    gateway   = { prefix = cidrsubnet(var.address_space, 3, 5), delegation = "Microsoft.Web/serverFarms" }
  }
}

resource "azurerm_subnet" "this" {
  for_each = local.subnets

  name                 = local.subnet_names[each.key]
  resource_group_name  = azurerm_resource_group.network.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [each.value.prefix]

  default_outbound_access_enabled = false

  # Network security groups apply to private endpoints only with this on.
  private_endpoint_network_policies = each.key == "endpoints" ? "Enabled" : "Disabled"

  dynamic "delegation" {
    for_each = each.value.delegation == null ? [] : [each.value.delegation]
    content {
      name = replace(delegation.value, "/", "-")
      service_delegation {
        name = delegation.value
      }
    }
  }

  # Azure fills in the actions each service needs on its delegated subnet;
  # they are the service's to decide.
  lifecycle {
    ignore_changes = [delegation[0].service_delegation[0].actions]
  }
}

# --- network security groups -------------------------------------------------
# Every subnet has one. Azure's default rules already refuse inbound traffic
# from the internet and allow it from inside the network; the rules below
# narrow that:
#   runners    no inbound at all: GitHub never needs an inbound connection,
#              and recommends refusing all of them
#   endpoints  HTTPS from inside the network, nothing else
#   gateway    outbound HTTPS to Azure Key Vault, a dependency of API
#              Management that Microsoft lists, explicit so that it survives
#              any later tightening of outbound rules. Inbound rules do not
#              apply to a Standard v2 integration subnet (Microsoft's
#              documentation), so none is written
#   apps       Azure's defaults: callers inside the network, and the load
#              balancer's health probes, which Container Apps needs
resource "azurerm_network_security_group" "this" {
  for_each = local.subnets

  name                = "nsg-${local.subnet_names[each.key]}"
  resource_group_name = azurerm_resource_group.network.name
  location            = azurerm_resource_group.network.location
  tags                = local.tags
}

locals {
  rules = {
    runners-deny-inbound = {
      nsg = "runners", direction = "Inbound", priority = 4000, access = "Deny", destination = "*", port = "*"
    }
    endpoints-https-from-network = {
      nsg = "endpoints", direction = "Inbound", priority = 100, access = "Allow", destination = "*", port = "443"
    }
    endpoints-deny-inbound = {
      nsg = "endpoints", direction = "Inbound", priority = 4000, access = "Deny", destination = "*", port = "*"
    }
    gateway-key-vault = {
      nsg = "gateway", direction = "Outbound", priority = 100, access = "Allow", destination = "AzureKeyVault", port = "443"
    }
  }
}

resource "azurerm_network_security_rule" "this" {
  for_each = local.rules

  name                        = each.key
  resource_group_name         = azurerm_resource_group.network.name
  network_security_group_name = azurerm_network_security_group.this[each.value.nsg].name
  priority                    = each.value.priority
  direction                   = each.value.direction
  access                      = each.value.access
  protocol                    = each.value.access == "Allow" ? "Tcp" : "*"
  # Allowed traffic comes from inside the network; refused traffic from
  # anywhere.
  source_address_prefix      = each.value.access == "Allow" ? "VirtualNetwork" : "*"
  source_port_range          = "*"
  destination_address_prefix = each.value.destination
  destination_port_range     = each.value.port
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = local.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

# --- private DNS --------------------------------------------------------------
# Inside the network, each service's usual name resolves to its private
# endpoint: the code and the CLI use the same addresses as anywhere else. The
# Container Apps environment's zone is named after its generated domain, so
# the environment root creates it.
resource "azurerm_private_dns_zone" "this" {
  for_each = local.zones

  name                = each.value
  resource_group_name = azurerm_resource_group.network.name
  tags                = local.tags

  depends_on = [azurerm_resource_provider_registration.this]
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = local.zones

  name                 = local.n.vnet
  private_dns_zone_id  = azurerm_private_dns_zone.this[each.key].id
  virtual_network_id   = azurerm_virtual_network.this.id
  registration_enabled = false
  tags                 = local.tags
}

# --- the shared registry, privately ------------------------------------------
# The registry lives in the shared subscription with public access disabled.
# Its private endpoint here lets the runners push (staging) and the
# environment's container app pull, through this network. The administrator
# applying the bootstrap owns both sides, so the connection is approved on
# creation.
resource "azurerm_private_endpoint" "registry" {
  name                = "pe-registry"
  resource_group_name = azurerm_resource_group.network.name
  location            = azurerm_resource_group.network.location
  subnet_id           = azurerm_subnet.this["endpoints"].id
  tags                = local.tags

  private_service_connection {
    name                           = "registry"
    private_connection_resource_id = var.registry_id
    subresource_names              = ["registry"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "registry"
    private_dns_zone_ids = [azurerm_private_dns_zone.this["registry"].id]
  }

  depends_on = [azurerm_subnet_network_security_group_association.this]
}
