# -----------------------------------------------------------------------------
# The training cluster: where pull-request training jobs and main's training
# run, on ephemeral runner Pods. Alone in its project, so its Workload
# Identity pool is not the serving cluster's, and it holds no Argo CD, no
# model and no credential to anything but GitHub (training/runners).
#
#   system   controller and listener, cluster add-ons
#   gpu      one runner per node; zero nodes when no job waits
# -----------------------------------------------------------------------------
locals {
  project = var.projects.training.id
  key     = "projects/${var.projects.security.id}/locations/${var.region}/keyRings/mlops/cryptoKeys/training"
}

module "network" {
  source = "../../modules/network"

  project_id  = local.project
  region      = var.region
  name        = "training"
  subnet_cidr = var.address_plan.nodes
  secondary_ranges = {
    pods     = var.address_plan.pods
    services = var.address_plan.services
  }

  # Runners and the controller talk to GitHub.
  nat = true
}

module "cluster" {
  source = "../../modules/gke"

  project_id = local.project
  region     = var.region
  name       = "training"

  network = {
    network        = module.network.network.id
    subnetwork     = module.network.subnetwork.id
    pods_range     = "pods"
    services_range = "services"
  }

  kms_key              = local.key
  node_service_account = "gke-nodes@${local.project}.iam.gserviceaccount.com"

  node_pools = {
    system = {
      machine_type = "e2-standard-4"
      min_nodes    = 1
      max_nodes    = 2
    }
    gpu = {
      machine_type = var.gpu.machine_type
      min_nodes    = 0
      max_nodes    = var.gpu.max_nodes
      disk_size_gb = 200 # images, datasets and checkpoints of one job
      labels       = { "workload" = "training-runner" }
      gpu          = { type = var.gpu.type, count = var.gpu.count }
    }
  }
}
