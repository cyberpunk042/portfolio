# Staging: the same shape as production, smaller. Every release goes here
# first, is evaluated on its own address, then promoted (pipeline README §3.4).
module "environment" {
  source = "../../modules/environment"

  environment   = "staging"
  name          = var.name
  unique_suffix = var.unique_suffix
  tenant_id     = var.tenant_id
  api_client_id = var.api_client_id

  # Basic v2: the LLM policies, no SLA. Staging serves only the pipeline.
  gateway = {
    sku             = "BasicV2_1"
    publisher_name  = "Acme"                  # EXAMPLE
    publisher_email = "platform@acme.example" # EXAMPLE
  }

  search = {
    sku             = "basic"
    replicas        = 1
    semantic_ranker = "free"
  }

  # Evaluation traffic only. At the pipeline's estimate (README §3.7) a pull
  # request costs about 2.4 million tokens (candidate and baseline) and its
  # merge 1.2 million more: 100 million a month is about 27 merged pull
  # requests. The app's share is the canary's smoke rows.
  token_limits = {
    app   = { per_minute = 20000, per_month = 2000000 }
    ci    = { per_minute = 60000, per_month = 100000000 }
    other = { per_minute = 5000, per_month = 500000 }
  }

  replicas = { min = 0, max = 2 }

  budget = {
    amount         = 300
    start_date     = "2027-01-01T00:00:00Z"    # EXAMPLE
    contact_emails = ["platform@acme.example"] # EXAMPLE
  }
}
