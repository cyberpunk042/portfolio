terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    # The MLflow database password: an ephemeral value, never in a plan or
    # in the state (main.tf).
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}
