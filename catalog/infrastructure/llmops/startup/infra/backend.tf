# Same storage account as bootstrap/, another key. The account name comes
# from the TF_STATE_STORAGE repository variable:
#
#   terraform init -backend-config="storage_account_name=$TF_STATE_STORAGE"
#
# Entra ID authentication (no account key); locking is a lease on the blob.
terraform {
  backend "azurerm" {
    container_name   = "tfstate"
    key              = "app.tfstate"
    use_azuread_auth = true
  }
}
