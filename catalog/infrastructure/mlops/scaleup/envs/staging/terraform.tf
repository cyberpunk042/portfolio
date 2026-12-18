terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}
