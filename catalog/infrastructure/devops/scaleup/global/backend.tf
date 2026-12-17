# Partial configuration: bucket and region come from the workflow
# (TF_STATE_BUCKET, AWS_REGION). The terraform-apply-global role may write
# under global/ only (bootstrap/state.tf).
terraform {
  backend "s3" {
    key          = "global/terraform.tfstate"
    use_lockfile = true
  }
}
