# Settings of the organisation's security services, reviewed like code. Not
# secrets: replace the example values with your own. accounts,
# organization_id and region come from repository variables (TF_VAR_* in
# .github/workflows/_root.yml).

# ../log-archive's output log_key_arn, the part after key/ (README §6.4).
log_key_id = "1234abcd-12ab-34cd-56ef-1234567890ab"

alert_emails = ["security@example.com"]

# unused_access_days = null # turns the paid unused-access analyzer off
