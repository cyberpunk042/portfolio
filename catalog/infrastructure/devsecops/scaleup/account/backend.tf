# Partial configuration: the bucket and region come from repository variables
# at init (.github/workflows/terraform.yml), so no account detail is committed.
# terraform-apply-account may write under account/ only (bootstrap/state.tf).
terraform {
  backend "s3" {
    key          = "account/terraform.tfstate"
    use_lockfile = true
  }
}
