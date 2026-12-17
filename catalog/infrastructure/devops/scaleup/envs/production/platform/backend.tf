# Partial configuration: bucket and region come from the workflow. The
# terraform-apply-production role may write under production/ only.
terraform {
  backend "s3" {
    key          = "production/platform/terraform.tfstate"
    use_lockfile = true
  }
}
