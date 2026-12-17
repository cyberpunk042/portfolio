mock_provider "aws" {
  source = "../../../tests/mocks"
}

mock_provider "kubernetes" {}

override_data {
  target = data.aws_eks_cluster.this
  values = {
    arn                   = "arn:aws:eks:ca-central-1:555566667777:cluster/platform-production"
    name                  = "platform-production"
    endpoint              = "https://MOCK.gr7.ca-central-1.eks.amazonaws.com"
    certificate_authority = [{ data = "bW9jaw==" }]
  }
}

variables {
  accounts = {
    shared     = "999988887777"
    staging    = "222233334444"
    production = "555566667777"
  }
  gitops_repository = { owner = "acme", name = "platform-deployments", owner_id = 1111, id = 4444 }
}

run "argo_deploys_the_production_overlays_to_this_cluster" {
  assert {
    condition     = output.namespaces == { for s in yamldecode(file("${path.root}/../../../services.yaml")).services : s => "${s}-production" }
    error_message = "One namespace per service of services.yaml, suffixed -production."
  }

  assert {
    condition     = startswith(output.repository_url, "https://codeconnections.ca-central-1.amazonaws.com/git-http/")
    error_message = "Argo CD reads the GitOps repository through the account's connection."
  }
}
