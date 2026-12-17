# Partial configuration: bucket and region are given at init by the
# workflow, from TF_TARGETS (staging account).
terraform {
  backend "s3" {
    key          = "staging/gitops/terraform.tfstate"
    use_lockfile = true
  }
}
