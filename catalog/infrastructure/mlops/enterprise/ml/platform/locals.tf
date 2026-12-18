locals {
  ml     = var.projects.ml.id
  region = var.region

  # The naming contract of bootstrap/identities.tf: every service account is
  # created there, and this root only refers to it.
  sa = {
    reader  = "ml-reader@${local.ml}.iam.gserviceaccount.com"
    trainer = "ml-trainer@${local.ml}.iam.gserviceaccount.com"
    builder = "ml-builder@${local.ml}.iam.gserviceaccount.com"
    mlflow  = "mlflow-server@${local.ml}.iam.gserviceaccount.com"
    nodes = {
      training = "gke-nodes@${var.projects.training.id}.iam.gserviceaccount.com"
      serving  = "gke-nodes@${var.projects.serving.id}.iam.gserviceaccount.com"
    }
  }

  # ...and of bootstrap/kms.tf.
  key = {
    for name in ["ml-artifacts", "ml-database"] :
    name => "projects/${var.projects.security.id}/locations/${local.region}/keyRings/mlops/cryptoKeys/${name}"
  }

  # Buckets, by a fixed naming contract that ml/github rebuilds.
  bucket = {
    dvc       = "${local.ml}-dvc"
    mlflow    = "${local.ml}-mlflow"
    inference = "${local.ml}-inference"
  }

  # The serving cluster's request-log exporter, as an IAM principal of that
  # cluster's Workload Identity pool (serving/platform creates the account).
  inference_exporter = "principal://iam.googleapis.com/projects/${var.projects.serving.number}/locations/global/workloadIdentityPools/${var.projects.serving.id}.svc.id.goog/subject/ns/churn-production/sa/inference-exporter"

  # Cloud Run's deterministic URL (https://SERVICE-PROJECT_NUMBER.REGION.run.app)
  # is known before the service exists. MLflow checks it as its own host
  # name, CI uses it as the tracking URI and as its ID tokens' audience.
  mlflow_name = "mlflow"
  mlflow_host = "${local.mlflow_name}-${var.projects.ml.number}.${local.region}.run.app"
  mlflow_url  = "https://${local.mlflow_host}"

  # IAM database user of a service account: its email without
  # ".gserviceaccount.com" (Cloud SQL docs, "Add an IAM user or service
  # account to a database instance").
  mlflow_db_user = trimsuffix(local.sa.mlflow, ".gserviceaccount.com")
}
