# Azure AI Search: the indexes the assistant retrieves from. One index per
# content version, named by a hash of the documents and the chunking
# settings (pipeline README §3.1); each revision of the app is pinned to one.
#
# Private: public network access disabled, reached through its private
# endpoint (network.tf); no trusted-service bypass. Keys are off
# (local_authentication_enabled = false): every query and every upload needs
# an Entra ID token with a Search Index Data role. Both are also enforced by
# Azure Policy in this subscription.
resource "azurerm_search_service" "this" {
  name                = local.n.search
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  sku                 = var.search.sku
  replica_count       = var.search.replicas
  partition_count     = 1

  local_authentication_enabled  = false
  public_network_access_enabled = false
  network_rule_bypass_option    = "None"

  # The retriever reranks every query with the semantic ranker.
  semantic_search_sku = var.search.semantic_ranker

  tags = local.tags
}
