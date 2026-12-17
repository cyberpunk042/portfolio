terraform {
  backend "s3" {
    key          = "staging/cluster/terraform.tfstate"
    use_lockfile = true
  }
}
