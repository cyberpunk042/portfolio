terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
    # GitHub's network settings resource (modules/landing-zone).
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}
