# Partial configuration: the bucket and region come from repository variables
# at init (.github/workflows/_root.yml). terraform-apply-github may write
# under github/ only, and has no other AWS permission (bootstrap/roles.tf).
terraform {
  backend "s3" {
    key          = "github/terraform.tfstate"
    use_lockfile = true
  }
}
