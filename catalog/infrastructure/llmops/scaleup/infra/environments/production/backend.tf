# The production state, in its own container: only tf-apply-production can write it
# (bootstrap/iam.tf). The account name comes from the TF_STATE_STORAGE
# repository variable:
#
#   terraform init -backend-config="storage_account_name=$TF_STATE_STORAGE"
#
# Entra ID authentication (no account key); locking is a lease on the blob.
terraform {
  backend "azurerm" {
    container_name   = "tfstate-production"
    key              = "production.tfstate"
    use_azuread_auth = true
  }
}
