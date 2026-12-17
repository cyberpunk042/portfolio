# Settings of the log archive, reviewed like code. accounts, organization_id
# and region come from repository variables (TF_VAR_* in
# .github/workflows/_root.yml).

log_retention_days = 400

# COMPLIANCE cannot be undone for the logs already written: try the stack
# out with GOVERNANCE first (README §8).
log_lock = { mode = "COMPLIANCE", days = 365 }
