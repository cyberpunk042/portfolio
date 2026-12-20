# API Management: the one door to the models. The app and the pipeline call
# it with their own Entra ID tokens; it checks who is calling, screens the
# question and its sources with Content Safety, counts their tokens against
# a limit, records the usage, and calls Foundry with its own identity
# (policies/llm.xml.tftpl).
#
# Keyless by design. Microsoft presents OAuth at the gateway as defence in
# depth on top of subscription keys; here there are no keys at all: a key is
# a secret to store, rotate and leak, and every caller is an Azure workload
# with a managed identity. The trade-off is that a caller is identified by
# its client application, not by a key per team (README §8).
#
# Private, both ways:
#   inbound   a private endpoint in snet-endpoints (network.tf); the public
#             endpoint is disabled once that endpoint exists (var.gateway,
#             README §6.4: Azure refuses to create a Standard v2 instance
#             with public access already disabled)
#   outbound  virtual network integration in snet-gateway: Foundry and
#             Content Safety are reached through their private endpoints.
#             "External" is how Azure names integration for Standard v2
#             (inbound stays on the gateway's own endpoint, which the line
#             above makes private).
resource "azurerm_api_management" "this" {
  name                = local.n.gateway
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  sku_name            = var.gateway.sku
  publisher_name      = var.gateway.publisher_name
  publisher_email     = var.gateway.publisher_email

  # Refuse management calls on API versions older than this one.
  min_api_version = "2021-08-01"

  public_network_access_enabled = var.gateway.public_network_access
  virtual_network_type          = "External"

  virtual_network_configuration {
    subnet_id = data.azurerm_subnet.this["gateway"].id
  }

  identity {
    type = "SystemAssigned"
  }

  security {
    frontend_ssl30_enabled = false
    frontend_tls10_enabled = false
    frontend_tls11_enabled = false
    backend_ssl30_enabled  = false
    backend_tls10_enabled  = false
    backend_tls11_enabled  = false
  }

  tags = local.tags
}

resource "azurerm_api_management_backend" "foundry" {
  name                = "foundry"
  resource_group_name = data.azurerm_resource_group.this.name
  api_management_name = azurerm_api_management.this.name
  protocol            = "http"
  url                 = local.n.foundry_endpoint
  description         = "The Foundry resource's OpenAI endpoint."

  tls {
    validate_certificate_chain = true
    validate_certificate_name  = true
  }
}

# No subscription key: the policy's token validation is the only way in.
resource "azurerm_api_management_api" "llm" {
  name                  = "llm"
  resource_group_name   = data.azurerm_resource_group.this.name
  api_management_name   = azurerm_api_management.this.name
  revision              = "1"
  display_name          = "LLM gateway"
  description           = "OpenAI-compatible routes to this environment's model deployments."
  path                  = local.n.api_path
  protocols             = ["https"]
  subscription_required = false
}

# Only the routes the assistant and the evaluation use. Anything else (model
# listing, fine-tuning, files, assistants) is 404 at the gateway.
#   v1 routes             the assistant's chat and embedding calls
#   deployments route     the evaluation SDK's judges (Azure OpenAI client)
locals {
  operations = {
    chat-v1      = { method = "POST", url = "/openai/v1/chat/completions", display = "Chat completions (v1)" }
    embedding-v1 = { method = "POST", url = "/openai/v1/embeddings", display = "Embeddings (v1)" }
    chat-legacy  = { method = "POST", url = "/openai/deployments/{deployment-id}/chat/completions", display = "Chat completions (deployment route)" }
  }
}

resource "azurerm_api_management_api_operation" "this" {
  for_each = local.operations

  operation_id        = each.key
  api_name            = azurerm_api_management_api.llm.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = data.azurerm_resource_group.this.name
  display_name        = each.value.display
  method              = each.value.method
  url_template        = each.value.url

  dynamic "template_parameter" {
    for_each = strcontains(each.value.url, "{deployment-id}") ? ["deployment-id"] : []
    content {
      name     = template_parameter.value
      type     = "string"
      required = true
    }
  }
}

# azurerm sends xml_content in the "rawxml" format (its source,
# api_management_api_policy/r_create.go): the C# policy expressions need no
# XML escaping.
resource "azurerm_api_management_api_policy" "llm" {
  api_name            = azurerm_api_management_api.llm.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = data.azurerm_resource_group.this.name

  xml_content = templatefile("${path.module}/policies/llm.xml.tftpl", {
    tenant_id     = var.tenant_id
    app_client_id = var.shared.identities.runtime.client_id
    ci_client_id  = var.shared.identities.ci.client_id
    client_ids = concat(
      [var.shared.identities.runtime.client_id, var.shared.identities.ci.client_id],
      var.extra_gateway_clients,
    )
    limits     = var.token_limits
    backend_id = azurerm_api_management_backend.foundry.name

    content_safety_endpoint = local.n.content_safety_endpoint
    harm_severity           = var.content_safety.harm_severity
    # The deployments that answer users, screened before every call. The
    # judge and the embedding model are not: the judge must read harmful
    # answers to score them, and an embedding generates nothing.
    screened_deployments = [local.deployments.chat, local.deployments.chat_candidate]
  })

  # The gateway signs in to Content Safety with its identity: the role must
  # exist before the first screened call.
  depends_on = [azurerm_role_assignment.gateway_content_safety]
}

# Token metrics go to Application Insights, signed in with the gateway's
# identity (Monitoring Metrics Publisher, iam.tf).
resource "azurerm_api_management_logger" "insights" {
  name                = "insights"
  resource_group_name = data.azurerm_resource_group.this.name
  api_management_name = azurerm_api_management.this.name
  resource_id         = azurerm_application_insights.this.id

  application_insights {
    connection_string  = azurerm_application_insights.this.connection_string
    identity_client_id = "SystemAssigned"
  }

  depends_on = [azurerm_role_assignment.gateway_metrics]
}

# Metrics on (llm-emit-token-metric needs it); no request or response body
# and no client IP: prompts and answers are personal data, and the
# assistant's own traces already cover the sampled share (redacted).
resource "azurerm_api_management_api_diagnostic" "insights" {
  identifier               = "applicationinsights"
  resource_group_name      = data.azurerm_resource_group.this.name
  api_management_name      = azurerm_api_management.this.name
  api_name                 = azurerm_api_management_api.llm.name
  api_management_logger_id = azurerm_api_management_logger.insights.id

  metrics_enabled     = true
  sampling_percentage = 100
  always_log_errors   = true
  log_client_ip       = false
  verbosity           = "error"

  frontend_request {
    body_bytes = 0
  }
  frontend_response {
    body_bytes = 0
  }
  backend_request {
    body_bytes = 0
  }
  backend_response {
    body_bytes = 0
  }
}
