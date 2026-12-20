# Identifiers only: CI sets them from the repository variables the bootstrap
# wrote (TF_VAR_*, .github/workflows/_root.yml). Sizes and contacts are in
# main.tf, reviewed like code.

variable "subscription_id" {
  description = "The production subscription (repository variable PRODUCTION_SUBSCRIPTION_ID)."
  type        = string
}

variable "shared_subscription_id" {
  description = "The shared subscription: identities and registry (repository variable SHARED_SUBSCRIPTION_ID)."
  type        = string
}

variable "tenant_id" {
  description = "Entra ID tenant (repository variable AZURE_TENANT_ID)."
  type        = string
}

variable "name" {
  description = "Short name (repository variable AZURE_NAME)."
  type        = string
}

variable "unique_suffix" {
  description = "Suffix of globally unique names (repository variable AZURE_UNIQUE_SUFFIX)."
  type        = string
}

variable "api_client_id" {
  description = "This environment's API application (repository variable API_CLIENT_ID_<ENV>)."
  type        = string
}
