# Partial configuration: bucket and region are given at init by the
# workflow, from TF_TARGETS (production account).
terraform {
  backend "s3" {
    key          = "production/platform/terraform.tfstate"
    use_lockfile = true
  }
}
