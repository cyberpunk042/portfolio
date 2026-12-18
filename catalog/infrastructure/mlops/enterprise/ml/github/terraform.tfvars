# Non-secret settings of this root that bootstrap does not publish.
# Replace the example values with yours before the first apply (README §6.4).

# The GitOps writer App (Contents: read and write, the GitOps repository only):
#   gh api apps/<app-slug> --jq .client_id
gitops_app_client_id = "Iv23liEXAMPLE0000000"

# The model risk team, by ID (names can be renamed, IDs cannot):
#   gh api orgs/<org>/teams/<team-slug> --jq .id
model_risk_reviewers = {
  teams = [1234567]
}
