# Settings of the baseline, reviewed like code. Not secrets: replace the
# example values with your own. account_id and region come from repository
# variables (TF_VAR_* in .github/workflows/terraform.yml).
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.

alert_emails = ["security@example.com"] # EXAMPLE

security_contact = {
  name  = "Security team"
  title = "Security contact"
  email = "security@example.com" # EXAMPLE
  phone = "+1-555-0100"          # EXAMPLE
}

monthly_budget_usd = 200 # EXAMPLE
