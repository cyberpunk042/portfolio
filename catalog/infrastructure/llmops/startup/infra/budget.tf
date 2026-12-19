# An alert, not a cap: Azure budgets notify, they do not stop resources. The
# hard limits are elsewhere: the deployments' capacity (tokens per minute),
# max_replicas, and the evaluation's token ceiling in the pipeline.
resource "azurerm_consumption_budget_resource_group" "this" {
  name              = "budget-${var.name}"
  resource_group_id = data.azurerm_resource_group.app.id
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
