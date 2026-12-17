# The security account, as the organisation's delegated policy
# administrator (bootstrap's delegation policy): it may create, change and
# attach SCPs, RCPs and EC2 declarative policies, nothing else of the
# organisation. CI never holds management-account credentials.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.accounts.security]

  default_tags {
    tags = {
      managed-by = "terraform"
      stack      = "devsecops-enterprise"
      root       = "organization"
    }
  }
}
