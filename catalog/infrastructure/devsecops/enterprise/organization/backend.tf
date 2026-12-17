# Partial configuration: the bucket and region come from repository variables
# at init (.github/workflows/_root.yml). terraform-apply-organization may
# write under organization/ only (bootstrap/state.tf).
terraform {
  backend "s3" {
    key          = "organization/terraform.tfstate"
    use_lockfile = true
  }
}
