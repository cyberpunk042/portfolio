# Unit tests: `terraform test` from training/cluster, against a mock provider.
mock_provider "google" {}

variables {
  projects = {
    security = { id = "acme-ml-security", number = "111111111111" }
    ml       = { id = "acme-ml", number = "222222222222" }
    training = { id = "acme-ml-training", number = "333333333333" }
    serving  = { id = "acme-ml-serving", number = "444444444444" }
  }
}

run "cluster_uses_its_own_project_and_key" {
  command = plan

  assert {
    condition     = module.cluster.workload_pool == "acme-ml-training.svc.id.goog"
    error_message = "The training cluster's identities live in the training project's pool."
  }
}

run "gpu_runners_scale_from_zero" {
  command = plan

  variables {
    gpu = { machine_type = "g2-standard-8", type = "nvidia-l4", count = 1, max_nodes = 2 }
  }

  assert {
    condition     = module.cluster.node_pools == tolist(["gpu", "system"])
    error_message = "A system pool and a GPU pool."
  }
}
