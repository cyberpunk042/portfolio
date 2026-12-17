# Partial configuration: bucket and region are given at init by the
# workflow, from TF_TARGETS (shared-services account). The state holds
# GitHub settings only: no AWS provider here, but the state still lives with
# the shared scope, under its apply role and key.
terraform {
  backend "s3" {
    key          = "shared/github/terraform.tfstate"
    use_lockfile = true
  }
}
