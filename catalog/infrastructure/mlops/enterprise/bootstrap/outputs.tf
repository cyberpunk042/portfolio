output "workload_identity_provider" {
  description = "Full resource name of the provider (GCP_WIF_PROVIDER of both repositories)."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "identities" {
  description = "Every service account of the stack, by role. The other roots rebuild the same emails from the naming contract (identities.tf)."
  value = {
    tf_plan  = google_service_account.tf_plan.email
    tf_apply = { for scope, sa in google_service_account.tf_apply : scope => sa.email }
    ml       = { for key, sa in google_service_account.ml : key => sa.email }
    mlflow   = google_service_account.mlflow.email
    nodes    = { for c, sa in google_service_account.nodes : c => sa.email }
  }
}

output "keys" {
  description = "Cloud KMS key IDs, by name. The other roots rebuild them from the naming contract (kms.tf)."
  value       = { for name, key in google_kms_crypto_key.this : name => key.id }
}

output "subjects" {
  description = "The exact OIDC subjects the apply and trainer/builder identities trust. Compare with a real token's `sub` if a job is refused."
  value       = local.subjects
}
