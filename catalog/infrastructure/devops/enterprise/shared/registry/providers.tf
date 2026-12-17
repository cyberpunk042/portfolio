# Credentials: the shared-services account's terraform-plan or
# terraform-apply, chained from the hub by the workflow. Pinned by ID, so a
# misconfigured job fails before it changes another account.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.accounts.shared]

  default_tags {
    tags = {
      managed-by  = "terraform"
      stack       = "devops-enterprise"
      root        = "shared/registry"
      environment = "shared"
    }
  }
}
