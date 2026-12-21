# Unit tests: `terraform test` from bootstrap/, against mock providers. No
# account, token or credentials are needed.
mock_provider "google" {
  mock_data "google_project" {
    defaults = {
      number = "123456789012"
    }
  }

  # Generated strings are not valid IAM members; all mocked accounts share
  # one well-formed identity, and the tests compare references to it.
  mock_resource "google_service_account" {
    defaults = {
      email  = "mock@acme-ml-shared.iam.gserviceaccount.com"
      member = "serviceAccount:mock@acme-ml-shared.iam.gserviceaccount.com"
      name   = "projects/acme-ml-shared/serviceAccounts/mock@acme-ml-shared.iam.gserviceaccount.com"
    }
  }

  mock_resource "google_iam_workload_identity_pool" {
    defaults = {
      name = "projects/123456789012/locations/global/workloadIdentityPools/github"
    }
  }
}

mock_provider "google-beta" {}
mock_provider "github" {}

# Mock providers cannot import; the override lets the import block through
# while keeping every configured argument for the assertions.
override_resource {
  target = google_storage_bucket.state
}

variables {
  infra_repository = { owner = "acme", name = "ml-platform", owner_id = 1111, id = 2222 }
  ml_repository    = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  projects = {
    shared     = "acme-ml-shared"
    staging    = "acme-ml-staging"
    production = "acme-ml-prod"
  }
  state_bucket         = "acme-ml-tfstate"
  production_reviewers = { teams = [4444] }
}

run "provider_trusts_two_repositories_by_id" {
  command = plan

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_condition == "assertion.repository_owner_id == '1111' && assertion.repository_id in ['2222', '3333']"
    error_message = "Only the infrastructure and ML repositories, by numeric owner and repository ID, may exchange tokens."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_mapping["google.subject"] == "assertion.sub"
    error_message = "google.subject must be the exact `sub`: apply and deploy identities are bound to it."
  }
}

run "apply_identities_need_their_environment" {
  assert {
    condition = {
      for scope, b in google_service_account_iam_member.tf_apply_wif : scope => b.member
      } == {
      global     = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-global"
      staging    = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-staging"
      production = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-production"
    }
    error_message = "Each apply identity trusts only jobs in its infra-<scope> environment of the infrastructure repository (immutable subject)."
  }

  assert {
    condition     = google_service_account_iam_member.tf_plan_wif.member == "principalSet://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/attribute.repository_id/2222"
    error_message = "tf-plan is for any branch of the infrastructure repository, and only that repository."
  }
}

run "legacy_subjects_use_names" {
  command = plan

  variables {
    subject_format = "legacy"
  }

  assert {
    condition     = local.subjects.infra_apply["production"] == "repo:acme/ml-platform:environment:infra-production" && local.subjects.ml_deploy["staging"] == "repo:acme/churn-model:environment:staging"
    error_message = "The legacy format is repo:OWNER/REPO:<context>."
  }
}

run "ml_identities_are_scoped_to_branch_or_environment" {
  assert {
    condition = (
      google_service_account_iam_member.ml_wif["reader"].member == "principalSet://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/attribute.repository_id/3333" &&
      google_service_account_iam_member.ml_wif["trainer"].member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/churn-model@3333:ref:refs/heads/main" &&
      google_service_account_iam_member.ml_wif["builder"].member == google_service_account_iam_member.ml_wif["trainer"].member
    )
    error_message = "Reader: any branch of the ML repository. Trainer and builder: main only."
  }

  assert {
    condition     = google_service_account_iam_member.deploy_wif["production"].member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/churn-model@3333:environment:production"
    error_message = "The production deployer trusts only jobs that passed the ML repository's production environment (its reviewers)."
  }

  assert {
    condition     = google_service_account.deploy["staging"].project == "acme-ml-staging" && google_service_account.deploy["production"].project == "acme-ml-prod"
    error_message = "Each deployer lives in its environment's project: the pipeline names no project, so gcloud uses the account's."
  }

  assert {
    condition     = google_service_account.runtime["production"].account_id == "churn-production-run" && google_service_account.runtime["production"].project == "acme-ml-prod"
    error_message = "Runtime identities follow the naming contract (<prefix>-<env>-run) in their environment's project."
  }
}

run "storage_access_is_audited" {
  command = plan

  assert {
    condition = google_project_iam_audit_config.storage.project == "acme-ml-shared" && google_project_iam_audit_config.storage.service == "storage.googleapis.com" && toset([
      for c in google_project_iam_audit_config.storage.audit_log_config : c.log_type
    ]) == toset(["ADMIN_READ", "DATA_READ", "DATA_WRITE"])
    error_message = "Every read and write in the shared project's buckets (state, DVC, MLflow artifacts) is recorded, in place of usage-log buckets."
  }
}

run "no_ci_identity_administers_iam" {
  command = plan

  assert {
    condition = length([
      for k, g in google_project_iam_member.tf_apply : k
      if can(regex("^roles/(owner|editor|resourcemanager\\.projectIamAdmin|iam\\.(serviceAccountAdmin|securityAdmin|roleAdmin|workloadIdentityPoolAdmin))$", g.role))
    ]) == 0
    error_message = "No apply identity may create identities, change trust or grant project-level roles: that is bootstrap's alone."
  }

  assert {
    condition = toset([for k, g in google_project_iam_member.tf_apply : "${g.project} ${g.role}" if startswith(k, "production/")]) == toset([
      "acme-ml-prod roles/bigquery.dataOwner",
      "acme-ml-prod roles/logging.configWriter",
      "acme-ml-prod roles/run.admin",
    ])
    error_message = "tf-apply-production holds exactly the serving roles, in the production project only."
  }

  assert {
    condition = toset([for k, g in google_project_iam_member.tf_apply : "${g.project} ${g.role}" if startswith(k, "staging/")]) == toset([
      "acme-ml-staging roles/bigquery.dataOwner",
      "acme-ml-staging roles/logging.configWriter",
      "acme-ml-staging roles/run.admin",
    ])
    error_message = "tf-apply-staging holds exactly the serving roles, in the staging project only."
  }

  assert {
    condition = toset([for k, g in google_project_iam_member.tf_apply : "${g.project} ${g.role}" if startswith(k, "global/")]) == toset([
      "acme-ml-shared roles/artifactregistry.admin",
      "acme-ml-shared roles/cloudsql.admin",
      "acme-ml-shared roles/run.admin",
      "acme-ml-shared roles/secretmanager.admin",
    ]) && google_project_iam_member.tf_apply_global_storage.role == "roles/storage.admin" && google_project_iam_member.tf_apply_global_storage.condition[0].title == "not-the-state-bucket"
    error_message = "tf-apply-global holds exactly the shared-project roles, and storage.admin only with the state bucket excluded."
  }

  assert {
    condition     = toset([for k, g in google_project_iam_member.tf_plan : g.role]) == toset(["roles/viewer", "roles/iam.securityReviewer"])
    error_message = "tf-plan is read-only."
  }
}

run "state_is_out_of_reach_except_own_prefix" {
  command = plan

  assert {
    condition     = google_project_iam_member.tf_apply_global_storage.condition[0].expression == "!(resource.name == 'projects/_/buckets/acme-ml-tfstate' || resource.name.startsWith('projects/_/buckets/acme-ml-tfstate/'))"
    error_message = "global's storage.admin must exclude the state bucket and its objects."
  }

  assert {
    condition     = google_storage_bucket_iam_member.tf_apply_state_write["staging"].condition[0].expression == "resource.name.startsWith('projects/_/buckets/acme-ml-tfstate/objects/staging/')"
    error_message = "An apply identity writes only its own state prefix."
  }

  assert {
    condition     = google_storage_bucket_iam_member.tf_apply_state_write["staging"].role == "roles/storage.objectUser" && google_storage_bucket_iam_member.tf_apply_state_read["staging"].role == "roles/storage.objectViewer"
    error_message = "Read every state, write its own."
  }

  assert {
    condition     = google_storage_bucket.state.deletion_policy == "PREVENT" && google_storage_bucket.state.versioning[0].enabled && google_storage_bucket.state.public_access_prevention == "enforced"
    error_message = "The state bucket is versioned, private and cannot be deleted."
  }
}

run "act_as_is_one_account_each" {
  command = plan

  assert {
    condition = toset(keys(google_service_account_iam_member.act_as)) == toset([
      "mlflow/tf-apply-global",
      "staging/tf-apply-staging", "staging/deploy-staging",
      "production/tf-apply-production", "production/deploy-production",
    ])
    error_message = "actAs: global's apply on MLflow's account; each environment's apply and deployer on that environment's runtime, nothing more."
  }

  assert {
    condition     = google_project_iam_member.mlflow_sql_client.role == "roles/cloudsql.client" && google_project_iam_member.mlflow_sql_client.project == "acme-ml-shared"
    error_message = "MLflow's runtime is the one runtime with a project-level role: Cloud SQL Client."
  }
}

run "service_agents_for_serving_projects" {
  command = plan

  assert {
    condition     = toset(keys(google_project_service_identity.run)) == toset(["acme-ml-staging", "acme-ml-prod"])
    error_message = "The Cloud Run service agents of the serving projects exist before global/ grants them registry access."
  }

  assert {
    condition     = toset(keys(google_workload_identity_service_agent.logging)) == toset(["acme-ml-staging", "acme-ml-prod"])
    error_message = "The Cloud Logging service agents of the serving projects exist before each environment grants them the prediction dataset."
  }

  assert {
    condition = alltrue([
      for id, m in google_project_iam_member.logging_agent :
      m.project == id && m.role == "roles/logging.serviceAgent" && m.member == "serviceAccount:service-123456789012@gcp-sa-logging.iam.gserviceaccount.com"
    ])
    error_message = "Each created Logging agent gets the role Google grants it automatically, on its own project."
  }
}

run "infra_environments_gate_the_apply_identities" {
  command = plan

  assert {
    condition     = github_repository_environment.infra["production"].prevent_self_review && !github_repository_environment.infra["production"].can_admins_bypass
    error_message = "infra-production: no self-review, no admin bypass."
  }

  assert {
    condition     = length(github_repository_environment.infra["production"].reviewers) == 1 && length(github_repository_environment.infra["staging"].reviewers) == 0
    error_message = "Reviewers on infra-production only."
  }

  assert {
    condition     = alltrue([for p in github_repository_environment_deployment_policy.infra_main : p.branch_pattern == "main"])
    error_message = "Every infra-* environment accepts main only."
  }

  assert {
    condition     = jsondecode(github_actions_variable.infra["GCP_PROJECTS"].value).production == { id = "acme-ml-prod", number = "123456789012" }
    error_message = "GCP_PROJECTS gives every root the project IDs and numbers."
  }
}

run "one_project_for_all_three" {
  command = plan

  variables {
    projects = { shared = "acme-ml", staging = "acme-ml", production = "acme-ml" }
  }

  assert {
    condition     = length(google_project_iam_member.tf_plan) == 2 && length(google_project_service_identity.run) == 1 && length(google_workload_identity_service_agent.logging) == 1
    error_message = "With one project, each grant and agent exists once."
  }
}

run "rejects_repositories_of_different_owners" {
  command = plan

  variables {
    ml_repository = { owner = "other", name = "churn-model", owner_id = 9999, id = 3333 }
  }

  expect_failures = [var.ml_repository]
}

run "rejects_a_subject_longer_than_google_allows" {
  command = plan

  variables {
    ml_repository = { owner = "acme", name = "a-repository-name-long-enough-to-push-the-subject-past-the-limit-of-google-subject-128", owner_id = 1111, id = 3333 }
  }

  expect_failures = [google_iam_workload_identity_pool_provider.github]
}
