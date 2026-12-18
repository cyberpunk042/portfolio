# Partial configuration: the bucket name is supplied at init time.
#
#   terraform init -backend-config="bucket=<state bucket>"
#
# The bucket does not exist before the first apply, which creates it (state.tf)
# with a local backend_override.tf (git-ignored), then migrates the state
# into it (README §6.1).
terraform {
  backend "gcs" {
    prefix = "bootstrap"
  }
}
