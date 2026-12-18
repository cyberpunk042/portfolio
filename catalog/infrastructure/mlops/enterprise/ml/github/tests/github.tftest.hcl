# Unit tests: `terraform test` from ml/github, against a mock provider.
mock_provider "github" {}

variables {
  projects = {
    security = { id = "acme-ml-security", number = "111111111111" }
    ml       = { id = "acme-ml", number = "222222222222" }
    training = { id = "acme-ml-training", number = "333333333333" }
    serving  = { id = "acme-ml-serving", number = "444444444444" }
  }
  ml_repository              = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  gitops_repository          = "platform-deployments"
  workload_identity_provider = "projects/111111111111/locations/global/workloadIdentityPools/github/providers/github"
  gitops_app_client_id       = "Iv23liABCDEF"
  model_risk_reviewers       = { teams = [5555] }
}

run "variables_match_the_pipeline_contract" {
  assert {
    condition = toset(keys(github_actions_variable.ml)) == toset([
      "GCP_WIF_PROVIDER", "GCP_ML_READER_SA", "GCP_ML_TRAINER_SA", "GCP_DEPLOY_SA", "MLFLOW_TRACKING_URI",
      "DVC_REMOTE_URL", "GCP_PROJECT_ID", "GCP_REGION", "GAR_REPOSITORY", "ML_REQUIRE_GPU",
      "GITOPS_APP_CLIENT_ID", "GITOPS_REPOSITORY", "PROMETHEUS_URL", "INFERENCE_SAMPLE_PREFIX",
    ])
    error_message = "Exactly the variables of the pipeline README §5.1."
  }

  assert {
    condition = (
      github_actions_variable.ml["MLFLOW_TRACKING_URI"].value == "https://mlflow-222222222222.northamerica-northeast1.run.app" &&
      github_actions_variable.ml["INFERENCE_SAMPLE_PREFIX"].value == "gs://acme-ml-inference/churn" &&
      github_actions_variable.ml["DVC_REMOTE_URL"].value == "gs://acme-ml-dvc/churn"
    )
    error_message = "The URLs and buckets ml/platform creates, by its naming contract."
  }

  assert {
    condition     = !anytrue([for k, v in github_actions_variable.ml : strcontains(lower(k), "key") || strcontains(lower(k), "token")])
    error_message = "No credential is published as a variable."
  }
}

run "model_risk_review_is_independent" {
  assert {
    condition = (
      github_repository_environment.ml["model-risk-review"].prevent_self_review &&
      length(github_repository_environment.ml["model-risk-review"].reviewers) == 1 &&
      alltrue([for e in github_repository_environment.ml : !e.can_admins_bypass])
    )
    error_message = "The model risk team approves, not the author; nobody bypasses."
  }

  assert {
    condition     = alltrue([for p in github_repository_environment_deployment_policy.ml_main : p.branch_pattern == "main"])
    error_message = "Every environment is main-only."
  }
}

run "ruleset_requires_the_model_gates" {
  assert {
    condition     = toset([for c in github_repository_ruleset.main.rules[0].required_status_checks[0].required_check : c.context]) == toset(["Lint & tests", "Reproduce, compare with champion, fairness"])
    error_message = "The pipeline's gates are required checks."
  }

  assert {
    condition     = github_repository_ruleset.main.rules[0].pull_request[0].require_code_owner_review
    error_message = "Code owners approve the rules that judge models."
  }
}

run "runner_groups_belong_to_this_repository" {
  assert {
    condition = alltrue([
      for g in [github_actions_runner_group.ml_training, github_actions_runner_group.ml_deploy] :
      g.visibility == "selected" && tolist(g.selected_repository_ids) == tolist([3333]) && !g.allows_public_repositories
    ])
    error_message = "Only the ML repository, never a public one."
  }

  assert {
    condition = (
      github_actions_runner_group.ml_deploy.restricted_to_workflows &&
      toset(github_actions_runner_group.ml_deploy.selected_workflows) == toset([
        "acme/churn-model/.github/workflows/ml-release.yml@refs/heads/main",
        "acme/churn-model/.github/workflows/ml-canary.yml@refs/heads/main",
      ])
    )
    error_message = "The in-cluster runners run main's release and canary workflows only."
  }
}
