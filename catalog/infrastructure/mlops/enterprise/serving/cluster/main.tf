# -----------------------------------------------------------------------------
# The serving cluster: KServe serves the model in two namespaces,
# churn-staging and churn-production (the pipeline's single ml-deploy runner
# group reads both, README §8). Alone in its project.
#
#   general  platform add-ons and CPU models, one node per zone at least
#   runners  the ml-deploy runners, tainted: CI never shares a node with a
#            model; zero nodes between jobs
#   gpu      models that need a GPU; zero nodes until one does
# -----------------------------------------------------------------------------
locals {
  project = var.projects.serving.id
  key     = "projects/${var.projects.security.id}/locations/${var.region}/keyRings/mlops/cryptoKeys/serving"
}

module "network" {
  source = "../../modules/network"

  project_id  = local.project
  region      = var.region
  name        = "serving"
  subnet_cidr = var.address_plan.nodes
  secondary_ranges = {
    pods     = var.address_plan.pods
    services = var.address_plan.services
  }

  # Runners and Argo CD talk to GitHub; Argo CD's images come from quay.io.
  nat = true
}

module "cluster" {
  source = "../../modules/gke"

  project_id = local.project
  region     = var.region
  name       = "serving"

  network = {
    network        = module.network.network.id
    subnetwork     = module.network.subnetwork.id
    pods_range     = "pods"
    services_range = "services"
  }

  kms_key              = local.key
  node_service_account = "gke-nodes@${local.project}.iam.gserviceaccount.com"

  node_pools = {
    general = {
      machine_type = var.serving_nodes.machine_type
      min_nodes    = var.serving_nodes.min_nodes
      max_nodes    = var.serving_nodes.max_nodes
    }
    runners = {
      machine_type = "e2-standard-4"
      min_nodes    = 0
      max_nodes    = 2
      labels       = { "workload" = "ci-runner" }
      taints       = [{ key = "workload", value = "ci-runner", effect = "NO_SCHEDULE" }]
    }
    gpu = {
      machine_type = var.gpu.machine_type
      min_nodes    = 0
      max_nodes    = var.gpu.max_nodes
      labels       = { "workload" = "gpu-model" }
      gpu          = { type = var.gpu.type, count = var.gpu.count }
    }
  }
}
