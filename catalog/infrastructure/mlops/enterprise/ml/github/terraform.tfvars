# Non-secret settings of this root that bootstrap does not publish.
# Replace the example values with yours before the first apply (README §6.4).
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.

# The GitOps writer App (Contents: read and write, the GitOps repository only):
#   gh api apps/<app-slug> --jq .client_id
gitops_app_client_id = "Iv23liEXAMPLE0000000" # EXAMPLE

# The model risk team, by ID (names can be renamed, IDs cannot):
#   gh api orgs/<org>/teams/<team-slug> --jq .id
model_risk_reviewers = {
  teams = [1234567] # EXAMPLE
}
