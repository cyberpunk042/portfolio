# Partial configuration: the storage account comes from the TF_STATE_STORAGE
# repository variable, so the same code works in any subscription:
#
#   terraform init -backend-config="storage_account_name=<account>"
#
# use_azuread_auth: the state is read and written with an Entra ID token, not
# an account key (shared keys are switched off on the account, state.tf).
# Locking uses a lease on the state blob, natively.
terraform {
  backend "azurerm" {
    container_name   = "tfstate"
    key              = "bootstrap.tfstate"
    use_azuread_auth = true
  }
}
