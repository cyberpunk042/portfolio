terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    # Configured by the caller for this environment's subscription.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    # Only for GitHub's network settings resource, which azurerm does not
    # manage (runners.tf).
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14"
    }
  }
}
