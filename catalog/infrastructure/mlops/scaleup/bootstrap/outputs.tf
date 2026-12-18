output "workload_identity_provider" {
  description = "Full resource name of the provider (GCP_WIF_PROVIDER of both repositories)."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "identities" {
  description = "Every service account of the stack, by role. global/ and envs/ rebuild the same emails from the naming contract (identities.tf)."
  value = {
    tf_plan  = google_service_account.tf_plan.email
    tf_apply = { for scope, sa in google_service_account.tf_apply : scope => sa.email }
    ml       = { for key, sa in google_service_account.ml : key => sa.email }
    deploy   = { for env, sa in google_service_account.deploy : env => sa.email }
    runtime  = { for env, sa in google_service_account.runtime : env => sa.email }
    mlflow   = google_service_account.mlflow.email
  }
}

output "subjects" {
  description = "The exact OIDC subjects the apply, trainer, builder and deploy identities trust. Compare with a real token's `sub` if a job is refused."
  value       = local.subjects
}
