# The ML repository's repository-level settings: the variables its workflows
# read (pipeline README §5.1) and the ruleset that guards main. Its
# `staging` and `production` environments belong to envs/<env>.
resource "github_actions_variable" "ml" {
  for_each = local.ml_variables

  repository    = var.ml_repository.name
  variable_name = each.key
  value         = each.value
}

locals {
  ml_variables = {
    GCP_WIF_PROVIDER    = var.workload_identity_provider
    GCP_ML_READER_SA    = local.sa.reader
    GCP_ML_TRAINER_SA   = local.sa.trainer
    GCP_DEPLOY_SA       = local.sa.builder # the build job's; each environment overrides it with its deployer
    MLFLOW_TRACKING_URI = local.mlflow_url
    DVC_REMOTE_URL      = "gs://${google_storage_bucket.dvc.name}/${var.dvc_prefix}"
    GCP_PROJECT_ID      = local.shared
    GCP_REGION          = var.region
    GAR_REPOSITORY      = google_artifact_registry_repository.models.repository_id
  }
}

resource "github_repository_ruleset" "main" {
  repository  = var.ml_repository.name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 1
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    # The model gate is a required check: a PR whose challenger loses to the
    # champion on the same rows cannot merge.
    required_status_checks {
      strict_required_status_checks_policy = true

      dynamic "required_check" {
        for_each = var.required_checks
        content {
          context        = required_check.value
          integration_id = 15368 # GitHub Actions
        }
      }
    }
  }
}
