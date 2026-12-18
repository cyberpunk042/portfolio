# -----------------------------------------------------------------------------
# The ml-deploy runner group: ephemeral runners inside the serving cluster
# (pipeline README §3.2). Each job's Pod can read the InferenceServices of
# both environments (namespaces.tf) and reach Prometheus and the models'
# internal URLs; it has no Google Cloud role, and it runs on its own
# tainted nodes, never next to a model.
# -----------------------------------------------------------------------------
locals {
  ghcr_cache = "${var.region}-docker.pkg.dev/${var.projects.ml.id}/ghcr"
  key        = "projects/${var.projects.security.id}/locations/${var.region}/keyRings/mlops/cryptoKeys/serving"
}

module "arc" {
  source = "../../modules/arc"

  project           = var.projects.serving
  region            = var.region
  kms_key           = local.key
  release_namespace = kubernetes_namespace_v1.releases.metadata[0].name

  github_config_url = "https://github.com/${var.ml_repository.owner}"
  github_app        = var.runner_app

  # runs-on: { group: ml-deploy, labels: [self-hosted, linux, x64] }
  scale_set = {
    name   = "ml-deploy"
    group  = "ml-deploy"
    labels = ["self-hosted", "linux", "x64"]
    min    = 0
    max    = 2
  }

  runner = {
    image          = "${local.ghcr_cache}/${var.runner_image.path}:${var.runner_image.tag}@${var.runner_image.digest}"
    kubernetes_api = true # kubectl get inferenceservice, with the Role in namespaces.tf
    node_selector  = { "workload" = "ci-runner" }
    tolerations    = [{ key = "workload", value = "ci-runner", effect = "NoSchedule" }]
    requests       = { cpu = "500m", memory = "1Gi" }
    limits         = { memory = "2Gi" }
  }

  controller = {
    chart_version = "0.15.1"
    image         = "${local.ghcr_cache}/actions/gha-runner-scale-set-controller"
    tag           = "0.15.1@sha256:4b51a20db717b194e2f3fa96cfe2ddcb21602811f79053c75fd1a383517b9f90"
  }
}
