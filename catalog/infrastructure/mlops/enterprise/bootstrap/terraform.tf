terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    # Only for google_project_service_identity (agents.tf), which is not in
    # the GA provider.
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.12"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}
