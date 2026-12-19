# Production: the release that passed staging, the same image digest, its
# own index build and canary (pipeline README §3.5).
module "environment" {
  source = "../../modules/environment"

  environment   = "production"
  name          = var.name
  unique_suffix = var.unique_suffix
  tenant_id     = var.tenant_id
  api_client_id = var.api_client_id

  # Standard v2: the gateway's SLA.
  gateway = {
    sku             = "StandardV2_1"
    publisher_name  = "Acme"                  # EXAMPLE
    publisher_email = "platform@acme.example" # EXAMPLE
  }

  # Two replicas: Azure AI Search's read availability SLA. The standard
  # semantic ranker: beyond the free 1,000 queries a month.
  search = {
    sku             = "basic"
    replicas        = 2
    semantic_ranker = "standard"
  }

  # Users' traffic, and a canary plus a daily trace evaluation for CI.
  token_limits = {
    app   = { per_minute = 60000, per_month = 30000000 }
    ci    = { per_minute = 40000, per_month = 10000000 }
    other = { per_minute = 5000, per_month = 1000000 }
  }

  # Always one copy running: no cold start for a user's first question.
  replicas = { min = 1, max = 5 }

  budget = {
    amount         = 900
    start_date     = "2027-01-01T00:00:00Z"    # EXAMPLE
    contact_emails = ["platform@acme.example"] # EXAMPLE
  }
}
