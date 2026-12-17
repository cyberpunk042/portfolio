# The security account, where CI's credentials already are: terraform-plan
# or terraform-apply-security (bootstrap/roles.tf). As the delegated
# administrator of GuardDuty, Security Hub, Inspector, Access Analyzer,
# AWS Config and StackSets, it configures them for the whole organisation
# without any credentials in the management account.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.accounts.security]

  default_tags {
    tags = {
      managed-by = "terraform"
      stack      = "devsecops-enterprise"
      root       = "security"
    }
  }
}
