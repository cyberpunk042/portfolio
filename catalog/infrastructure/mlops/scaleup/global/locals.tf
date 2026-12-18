locals {
  shared = var.projects.shared.id

  # The naming contract of bootstrap/identities.tf: every service account is
  # created there, and this root only refers to it.
  sa = {
    reader  = "ml-reader@${local.shared}.iam.gserviceaccount.com"
    trainer = "ml-trainer@${local.shared}.iam.gserviceaccount.com"
    builder = "ml-builder@${local.shared}.iam.gserviceaccount.com"
    mlflow  = "mlflow-server@${local.shared}.iam.gserviceaccount.com"
    deploy = {
      staging    = "deploy-staging@${var.projects.staging.id}.iam.gserviceaccount.com"
      production = "deploy-production@${var.projects.production.id}.iam.gserviceaccount.com"
    }
  }

  # Cloud Run service agents of the serving projects (created by bootstrap).
  run_agents = toset([
    for env in ["staging", "production"] :
    "serviceAccount:service-${var.projects[env].number}@serverless-robot-prod.iam.gserviceaccount.com"
  ])

  dvc_bucket              = coalesce(var.dvc_bucket, "${local.shared}-dvc")
  mlflow_artifacts_bucket = coalesce(var.mlflow_artifacts_bucket, "${local.shared}-mlflow")

  # Cloud Run's deterministic URL (https://SERVICE-PROJECT_NUMBER.REGION.run.app)
  # is known before the service exists. MLflow needs its own host name at
  # start-up (MLFLOW_SERVER_ALLOWED_HOSTS), and CI uses the same URL as the
  # tracking URI and as the audience of its ID tokens.
  mlflow_name = "mlflow"
  mlflow_host = "${local.mlflow_name}-${var.projects.shared.number}.${var.region}.run.app"
  mlflow_url  = "https://${local.mlflow_host}"
}
