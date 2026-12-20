terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    # The environment's subscription.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    # Only for the container app's authentication settings, which azurerm
    # does not manage (README §8).
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14"
    }
  }
}
