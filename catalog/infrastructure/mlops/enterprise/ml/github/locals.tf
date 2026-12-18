locals {
  ml  = var.projects.ml.id
  org = var.ml_repository.owner

  # The naming contracts of bootstrap/identities.tf and ml/platform.
  sa = {
    reader  = "ml-reader@${local.ml}.iam.gserviceaccount.com"
    trainer = "ml-trainer@${local.ml}.iam.gserviceaccount.com"
    builder = "ml-builder@${local.ml}.iam.gserviceaccount.com"
  }
  mlflow_url = "https://mlflow-${var.projects.ml.number}.${var.region}.run.app"

  # The pipeline's contract (pipeline README §5.1), with Scale-up's names.
  ml_variables = {
    GCP_WIF_PROVIDER        = var.workload_identity_provider
    GCP_ML_READER_SA        = local.sa.reader
    GCP_ML_TRAINER_SA       = local.sa.trainer
    GCP_DEPLOY_SA           = local.sa.builder # pushes the image; deployment is a GitOps commit
    MLFLOW_TRACKING_URI     = local.mlflow_url
    DVC_REMOTE_URL          = "gs://${local.ml}-dvc/churn"
    GCP_PROJECT_ID          = local.ml
    GCP_REGION              = var.region
    GAR_REPOSITORY          = "models"
    ML_REQUIRE_GPU          = tostring(var.require_gpu)
    GITOPS_APP_CLIENT_ID    = var.gitops_app_client_id
    GITOPS_REPOSITORY       = var.gitops_repository
    PROMETHEUS_URL          = "http://prometheus-operated.monitoring.svc:9090" # in the serving cluster
    INFERENCE_SAMPLE_PREFIX = "gs://${local.ml}-inference/churn"
  }

  # Workflows of the ML repository on main, as runner-group policies name
  # them: OWNER/REPO/.github/workflows/FILE@refs/heads/main.
  main_workflow = { for f in ["ml-release.yml", "ml-canary.yml"] : f => "${local.org}/${var.ml_repository.name}/.github/workflows/${f}@refs/heads/main" }
}
