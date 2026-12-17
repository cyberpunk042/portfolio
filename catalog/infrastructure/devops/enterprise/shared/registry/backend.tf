# Partial configuration: bucket and region are given at init by the
# workflow, from TF_TARGETS (shared-services account).
terraform {
  backend "s3" {
    key          = "shared/registry/terraform.tfstate"
    use_lockfile = true
  }
}
