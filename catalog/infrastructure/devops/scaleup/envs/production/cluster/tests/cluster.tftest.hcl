mock_provider "aws" {
  source = "../../../tests/mocks"
}

mock_provider "kubernetes" {}

run "namespace_for_the_pipeline" {
  assert {
    condition     = output.namespace == "app"
    error_message = "The pipeline deploys into `app` (_deploy.yml)."
  }
}
