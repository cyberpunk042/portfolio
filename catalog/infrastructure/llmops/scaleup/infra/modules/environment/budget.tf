# An alert, not a cap: Azure budgets notify, they do not stop resources. The
# hard limits are elsewhere: the gateway's token limits per caller, the
# deployments' capacity, the replica ceiling, and the pipeline's token
# ceilings per run.
resource "azurerm_consumption_budget_resource_group" "this" {
  name              = "budget-${var.name}-${var.environment}"
  resource_group_id = data.azurerm_resource_group.this.id
  amount            = var.budget.amount
  time_grain        = "Monthly"

  time_period {
    start_date = var.budget.start_date
  }

  notification {
    enabled        = true
    operator       = "GreaterThanOrEqualTo"
    threshold      = 80
    threshold_type = "Actual"
    contact_emails = var.budget.contact_emails
  }

  notification {
    enabled        = true
    operator       = "GreaterThanOrEqualTo"
    threshold      = 100
    threshold_type = "Forecasted"
    contact_emails = var.budget.contact_emails
  }
}
