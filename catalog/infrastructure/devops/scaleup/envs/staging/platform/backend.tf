# Partial configuration: bucket and region come from the workflow. The
# terraform-apply-staging role may write under staging/ only.
terraform {
  backend "s3" {
    key          = "staging/platform/terraform.tfstate"
    use_lockfile = true
  }
}
