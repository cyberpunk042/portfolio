# Unit tests: `terraform test` from serving/cluster, against a mock provider.
mock_provider "google" {}

variables {
  projects = {
    security = { id = "acme-ml-security", number = "111111111111" }
    ml       = { id = "acme-ml", number = "222222222222" }
    training = { id = "acme-ml-training", number = "333333333333" }
    serving  = { id = "acme-ml-serving", number = "444444444444" }
  }
}

run "cluster_uses_its_own_project" {
  command = plan

  assert {
    condition     = module.cluster.workload_pool == "acme-ml-serving.svc.id.goog"
    error_message = "The serving cluster's identities live in the serving project's pool, not the training one's."
  }

  assert {
    condition     = module.cluster.node_pools == tolist(["general", "gpu", "runners"])
    error_message = "General, GPU and dedicated runner pools."
  }
}
