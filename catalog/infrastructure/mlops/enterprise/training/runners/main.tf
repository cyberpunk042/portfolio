# -----------------------------------------------------------------------------
# The ml-training runner group: ephemeral GPU runners for pull-request
# reproduction and main's training (pipeline README §3.2).
#
# Nothing else runs in this cluster: no Argo CD, no model, no Kubernetes
# token for jobs, no Google Cloud role for any Pod. A job's only cloud
# credential is the one it gets from GitHub OIDC, for that job.
# -----------------------------------------------------------------------------
locals {
  ghcr_cache = "${var.region}-docker.pkg.dev/${var.projects.ml.id}/ghcr"
  key        = "projects/${var.projects.security.id}/locations/${var.region}/keyRings/mlops/cryptoKeys/training"
}

module "arc" {
  source = "../../modules/arc"

  project           = var.projects.training
  region            = var.region
  kms_key           = local.key
  release_namespace = kubernetes_namespace_v1.releases.metadata[0].name

  github_config_url = "https://github.com/${var.ml_repository.owner}"
  github_app        = var.runner_app

  # runs-on: { group: ml-training, labels: [self-hosted, linux, x64, gpu] }
  scale_set = {
    name   = "ml-training"
    group  = "ml-training"
    labels = ["self-hosted", "linux", "x64", "gpu"]
    min    = 0
    max    = var.max_runners
  }

  # One runner per GPU node: asking for the node's GPUs brings one up from
  # zero, and the taint GKE puts on GPU nodes is tolerated.
  runner = {
    image         = "${local.ghcr_cache}/${var.runner_image.path}:${var.runner_image.tag}@${var.runner_image.digest}"
    node_selector = { "workload" = "training-runner" }
    tolerations   = [{ key = "nvidia.com/gpu", operator = "Exists", effect = "NoSchedule" }]
    requests      = { cpu = "6", memory = "24Gi" }
    limits        = { memory = "28Gi", "nvidia.com/gpu" = tostring(var.gpus_per_runner) }
  }

  controller = {
    chart_version = "0.15.1"
    image         = "${local.ghcr_cache}/actions/gha-runner-scale-set-controller"
    tag           = "0.15.1@sha256:4b51a20db717b194e2f3fa96cfe2ddcb21602811f79053c75fd1a383517b9f90"
  }
}
