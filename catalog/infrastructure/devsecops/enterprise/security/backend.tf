# Partial configuration: the bucket and region come from repository variables
# at init (.github/workflows/_root.yml). terraform-apply-security may write
# under security/ only (bootstrap/state.tf).
terraform {
  backend "s3" {
    key          = "security/terraform.tfstate"
    use_lockfile = true
  }
}
