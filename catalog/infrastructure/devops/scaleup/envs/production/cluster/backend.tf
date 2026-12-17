terraform {
  backend "s3" {
    key          = "production/cluster/terraform.tfstate"
    use_lockfile = true
  }
}
