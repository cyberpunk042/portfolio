# Partial configuration: the bucket and region come from repository variables
# at init (.github/workflows/_root.yml). The state lives in the security
# account with every other root's; terraform-apply-log-archive may write
# under log-archive/ only (bootstrap/state.tf).
terraform {
  backend "s3" {
    key          = "log-archive/terraform.tfstate"
    use_lockfile = true
  }
}
