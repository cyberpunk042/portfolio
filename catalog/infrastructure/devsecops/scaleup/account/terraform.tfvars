# Settings of the account baseline, reviewed like code. Not secrets: replace
# the example values with your own. account_id and region come from
# repository variables (TF_VAR_* in .github/workflows/_root.yml).

alert_emails = ["security@example.com"]

security_contact = {
  name  = "Security team"
  title = "Security contact"
  email = "security@example.com"
  phone = "+1-555-0100"
}

monthly_budget_usd = 2000

# log_lock = { mode = "COMPLIANCE", days = 365 } # once the retention is settled (README §8)
