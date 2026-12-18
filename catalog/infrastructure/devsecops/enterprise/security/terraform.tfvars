# Settings of the organisation's security services, reviewed like code. Not
# secrets: replace the example values with your own. accounts,
# organization_id and region come from repository variables (TF_VAR_* in
# .github/workflows/_root.yml).
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.

# ../log-archive's output log_key_arn, the part after key/ (README §6.4).
log_key_id = "1234abcd-12ab-34cd-56ef-1234567890ab" # EXAMPLE

alert_emails = ["security@example.com"] # EXAMPLE

# unused_access_days = null # turns the paid unused-access analyzer off
