# Non-secret settings of this root that bootstrap does not publish.
# Replace the example values with yours before the first apply (README §6.3).
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.

# The training cluster's runner controller App (organisation permission
# Self-hosted runners: read and write), installed on the organisation. Not
# the serving cluster's App. Its private key is added to Secret Manager by
# an administrator, never through Terraform.
#   gh api apps/<app-slug> --jq .id
#   installation ID: the number at the end of the installation's settings URL
#   (github.com/organizations/<org>/settings/installations/<id>)
runner_app = {
  id              = "2345678"  # EXAMPLE
  installation_id = "45678901" # EXAMPLE
}
