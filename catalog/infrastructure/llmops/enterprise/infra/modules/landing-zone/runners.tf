# GitHub-hosted runners inside this network (pipeline README §3.8).
#
# GitHub places each runner's network interface in snet-runners, so a job on
# the environment's runner group reaches the private endpoints and resolves
# their names through the private DNS zones, like any machine here.
#
# The GitHub side is set up by hand (README §6.3): the integrations/github
# provider cannot create a hosted network configuration or a hosted runner
# group. It needs the GitHubId this resource returns (output
# runner_network_settings_id).

# The runners' way out: GitHub, the package registries, Entra ID and Azure
# Resource Manager are on the internet. One static address, which you can add
# to GitHub's IP allow list or your firewalls; Azure's implicit outbound
# access would give unpredictable ones (GitHub's documentation).
resource "azurerm_public_ip" "runners" {
  name                = local.n.runner_public_ip
  resource_group_name = azurerm_resource_group.network.name
  location            = azurerm_resource_group.network.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags

  depends_on = [azurerm_resource_provider_registration.this]
}

resource "azurerm_nat_gateway" "runners" {
  name                    = local.n.runner_nat
  resource_group_name     = azurerm_resource_group.network.name
  location                = azurerm_resource_group.network.location
  sku_name                = "Standard"
  idle_timeout_in_minutes = 10
  tags                    = local.tags
}

resource "azurerm_nat_gateway_public_ip_association" "runners" {
  nat_gateway_id       = azurerm_nat_gateway.runners.id
  public_ip_address_id = azurerm_public_ip.runners.id
}

resource "azurerm_subnet_nat_gateway_association" "runners" {
  subnet_id      = azurerm_subnet.this["runners"].id
  nat_gateway_id = azurerm_nat_gateway.runners.id
}

# GitHub's network settings resource: it delegates snet-runners to GitHub
# Actions for this organisation, and puts a service association link on the
# subnet so it cannot be deleted while GitHub uses it. API version from
# GitHub's documentation.
resource "azapi_resource" "runner_network_settings" {
  type      = "GitHub.Network/networkSettings@2024-04-02"
  name      = local.n.runner_settings
  parent_id = azurerm_resource_group.network.id
  location  = var.location

  body = {
    properties = {
      subnetId   = azurerm_subnet.this["runners"].id
      businessId = var.github_business_id
    }
  }

  # The ID GitHub asks for when you create the network configuration.
  response_export_values = ["tags.GitHubId"]

  tags = local.tags

  # The subnet must have its security group and its way out before GitHub
  # places a runner in it.
  depends_on = [
    azurerm_resource_provider_registration.this,
    azurerm_subnet_network_security_group_association.this,
    azurerm_subnet_nat_gateway_association.runners,
  ]
}
