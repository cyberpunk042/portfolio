mock_provider "aws" {
  source = "../../../tests/mocks"
}

variables {
  accounts = {
    shared     = "999988887777"
    staging    = "222233334444"
    production = "555566667777"
  }
  infra_repository = { owner = "acme", name = "infra", owner_id = 1111, id = 3333 }
}

run "names_follow_the_bootstrap_contract" {
  assert {
    condition     = module.environment.cluster_name == "platform-staging"
    error_message = "The cluster is platform-staging (bootstrap/main.tf names its Argo CD role after it)."
  }

  assert {
    condition     = output.runner_label_prefix == "codebuild-platform-staging-runner"
    error_message = "The workflows address the runner by this label."
  }
}

run "every_listed_service_gets_a_namespace_grant" {
  assert {
    condition     = tolist(module.environment.app_namespaces) == sort([for s in yamldecode(file("${path.root}/../../../services.yaml")).services : "${s}-staging"])
    error_message = "Argo CD may deploy to <service>-staging for each service of services.yaml."
  }
}
