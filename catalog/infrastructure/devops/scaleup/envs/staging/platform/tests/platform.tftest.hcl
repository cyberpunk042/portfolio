mock_provider "aws" {
  source = "../../../tests/mocks"
}

mock_provider "github" {}

variables {
  app_repository = {
    owner    = "acme"
    name     = "web"
    owner_id = 1111
    id       = 2222
  }
}

run "staging_settings" {
  assert {
    condition     = output.cluster_name == "staging"
    error_message = "The cluster is named after the environment."
  }

  assert {
    condition     = module.environment.github_variables["APP_URL"] == "https://staging.app.example.com"
    error_message = "APP_URL is this environment's URL."
  }
}
