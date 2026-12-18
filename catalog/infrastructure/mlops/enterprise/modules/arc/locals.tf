locals {
  ns = var.namespaces

  # Kubernetes service accounts this module creates.
  controller_sa  = "arc-controller"
  runner_sa      = "runner"
  secret_sync_sa = "arc-secret-sync"

  # The Kubernetes Secret ARC reads (githubConfigSecret), and its keys.
  github_secret = "arc-github-app"

  # Secret Manager secrets, one per key of that Secret.
  app_secrets = {
    github_app_id              = "arc-${var.scale_set.name}-app-id"
    github_app_installation_id = "arc-${var.scale_set.name}-installation-id"
    github_app_private_key     = "arc-${var.scale_set.name}-private-key"
  }

  # The secret-sync service account as an IAM principal of this cluster's
  # Workload Identity pool (Secret Manager docs, "Synchronize secrets").
  secret_sync_principal = "principal://iam.googleapis.com/projects/${var.project.number}/locations/global/workloadIdentityPools/${var.project.id}.svc.id.goog/subject/ns/${local.ns.runners}/sa/${local.secret_sync_sa}"

  chart_repository = "oci://ghcr.io/actions/actions-runner-controller-charts"

  # Pod Security "restricted" for the runner container.
  restricted = {
    runAsNonRoot             = true
    runAsUser                = 1001 # `runner` in the actions-runner image
    allowPrivilegeEscalation = false
    capabilities             = { drop = ["ALL"] }
    seccompProfile           = { type = "RuntimeDefault" }
  }
}
