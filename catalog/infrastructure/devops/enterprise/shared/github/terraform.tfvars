# Non-secret settings of this root that bootstrap does not publish.
# Replace with your App's values (README §6.4):
#   gh api apps/<app-slug> --jq '{client_id: .client_id, app_id: .id}'
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.
gitops_app = {
  client_id = "Iv23liEXAMPLE0000000" # EXAMPLE
  app_id    = 1234567                # EXAMPLE
}
