# Unit tests: `terraform test` from bootstrap/, against mock providers. No
# account, token or credentials are needed.
mock_provider "google" {
  mock_data "google_project" {
    defaults = {
      number = "123456789012"
    }
  }

  mock_data "google_storage_project_service_account" {
    defaults = {
      member = "serviceAccount:service-123456789012@gs-project-accounts.iam.gserviceaccount.com"
    }
  }

  # Generated strings are not valid IAM members; all mocked accounts share
  # one well-formed identity, and the tests compare references to it.
  mock_resource "google_service_account" {
    defaults = {
      email  = "mock@acme-ml-security.iam.gserviceaccount.com"
      member = "serviceAccount:mock@acme-ml-security.iam.gserviceaccount.com"
      name   = "projects/acme-ml-security/serviceAccounts/mock@acme-ml-security.iam.gserviceaccount.com"
    }
  }

  mock_resource "google_iam_workload_identity_pool" {
    defaults = {
      name = "projects/123456789012/locations/global/workloadIdentityPools/github"
    }
  }

}

mock_provider "google-beta" {
  mock_resource "google_project_service_identity" {
    defaults = {
      member = "serviceAccount:service-123456789012@gcp-sa-mock.iam.gserviceaccount.com"
    }
  }
}

mock_provider "github" {}

variables {
  infra_repository  = { owner = "acme", name = "ml-platform", owner_id = 1111, id = 2222 }
  ml_repository     = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  gitops_repository = "platform-deployments"
  projects = {
    security = "acme-ml-security"
    ml       = "acme-ml"
    training = "acme-ml-training"
    serving  = "acme-ml-serving"
  }
  state_bucket     = "acme-ml-tfstate"
  change_approvers = { teams = [4444] }
}

run "provider_trusts_two_repositories_by_id" {
  command = plan

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_condition == "assertion.repository_owner_id == '1111' && assertion.repository_id in ['2222', '3333']"
    error_message = "Only the infrastructure and ML repositories, by numeric owner and repository ID, may exchange tokens."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_mapping["google.subject"] == "assertion.sub"
    error_message = "google.subject must be the exact `sub`: apply and trainer identities are bound to it."
  }
}

run "apply_identities_need_their_environment" {
  assert {
    condition = {
      for scope, b in google_service_account_iam_member.tf_apply_wif : scope => b.member
      } == {
      ml       = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-ml"
      training = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-training"
      serving  = "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/ml-platform@2222:environment:infra-serving"
    }
    error_message = "Each apply identity trusts only jobs in its infra-<scope> environment of the infrastructure repository (immutable subject)."
  }

  assert {
    condition     = google_service_account_iam_member.tf_plan_wif.member == "principalSet://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/attribute.repository_id/2222"
    error_message = "tf-plan is for any ref of the infrastructure repository, and only that repository."
  }
}

run "ml_identities_by_branch" {
  assert {
    condition = (
      google_service_account_iam_member.ml_wif["reader"].member == "principalSet://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/attribute.repository_id/3333" &&
      google_service_account_iam_member.ml_wif["trainer"].member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:acme@1111/churn-model@3333:ref:refs/heads/main" &&
      google_service_account_iam_member.ml_wif["builder"].member == google_service_account_iam_member.ml_wif["trainer"].member
    )
    error_message = "Reader: any branch of the ML repository. Trainer and builder: main only."
  }
}

run "legacy_subjects_use_names" {
  variables {
    subject_format = "legacy"
  }

  assert {
    condition     = local.subjects.ml_main == "repo:acme/churn-model:ref:refs/heads/main"
    error_message = "Legacy subjects are repo:OWNER/REPO:<context>."
  }
}

run "projects_must_differ" {
  command = plan

  variables {
    projects = {
      security = "acme-ml-security"
      ml       = "acme-ml"
      training = "acme-ml-shared-cluster"
      serving  = "acme-ml-shared-cluster"
    }
  }

  expect_failures = [var.projects]
}

run "repositories_share_an_owner" {
  command = plan

  variables {
    ml_repository = { owner = "other", name = "churn-model", owner_id = 9999, id = 3333 }
  }

  expect_failures = [var.ml_repository]
}

# Every apply identity holds exactly these project roles, each in its own
# project; none holds IAM administration or any Cloud KMS role.
run "apply_roles_are_exactly_these" {
  assert {
    condition = {
      for k, m in google_project_iam_member.tf_apply : k => m.project
      } == {
      "ml/roles/artifactregistry.admin"          = "acme-ml"
      "ml/roles/cloudsql.admin"                  = "acme-ml"
      "ml/roles/compute.networkAdmin"            = "acme-ml"
      "ml/roles/run.admin"                       = "acme-ml"
      "ml/roles/servicenetworking.networksAdmin" = "acme-ml"
      "ml/roles/storage.admin"                   = "acme-ml"
      "training/roles/compute.networkAdmin"      = "acme-ml-training"
      "training/roles/container.admin"           = "acme-ml-training"
      "training/roles/secretmanager.admin"       = "acme-ml-training"
      "serving/roles/compute.networkAdmin"       = "acme-ml-serving"
      "serving/roles/container.admin"            = "acme-ml-serving"
      "serving/roles/secretmanager.admin"        = "acme-ml-serving"
    }
    error_message = "The apply identities' project roles changed; update this test only with a reviewed reason."
  }

  assert {
    condition     = alltrue([for m in google_project_iam_member.tf_apply : !can(regex("(iam|resourcemanager|cloudkms|owner|editor)", m.role))])
    error_message = "No CI identity may administer IAM, projects or keys."
  }
}

run "plan_identity_is_read_only" {
  assert {
    condition     = toset([for m in google_project_iam_member.tf_plan : m.role]) == toset(["roles/viewer", "roles/iam.securityReviewer", "roles/container.viewer"])
    error_message = "tf-plan reads; it never writes."
  }

  assert {
    condition     = google_storage_bucket_iam_member.tf_plan_state.role == "roles/storage.objectViewer"
    error_message = "tf-plan reads state but cannot write it, nor its lock."
  }
}

run "state_writes_are_confined_to_the_scope" {
  assert {
    condition     = google_storage_bucket_iam_member.tf_apply_state_write["serving"].condition[0].expression == "resource.name.startsWith('projects/_/buckets/acme-ml-tfstate/objects/serving/')"
    error_message = "An apply identity writes only under its own scope's prefix."
  }
}

run "keys_are_rotated_protected_and_regional" {
  assert {
    condition     = alltrue([for k in google_kms_crypto_key.this : k.rotation_period == "7776000s" && k.deletion_policy == "PREVENT"])
    error_message = "Every key rotates every 90 days and cannot be deleted by Terraform."
  }

  assert {
    condition     = google_kms_key_ring.this.location == "northamerica-northeast1" && google_kms_key_ring.this.project == "acme-ml-security"
    error_message = "Keys live in the security project, in the region of the data."
  }

  assert {
    condition     = keys(google_kms_crypto_key.this) == ["ml-artifacts", "ml-database", "serving", "tfstate", "training"]
    error_message = "One key per class of data, one per cluster."
  }
}

run "keys_are_used_by_service_agents_only" {
  assert {
    condition     = alltrue([for m in google_kms_crypto_key_iam_member.agents : m.role == "roles/cloudkms.cryptoKeyEncrypterDecrypter" && can(regex("^serviceAccount:service-[0-9]+@", m.member))])
    error_message = "Only Google service agents may use a key."
  }

  assert {
    condition = (
      google_kms_crypto_key_iam_member.agents["training/gke"].member == "serviceAccount:service-123456789012@container-engine-robot.iam.gserviceaccount.com" &&
      google_kms_crypto_key_iam_member.agents["training/compute"].member == "serviceAccount:service-123456789012@compute-system.iam.gserviceaccount.com"
    )
    error_message = "The GKE agent encrypts Secrets in etcd; the Compute Engine agent encrypts boot disks."
  }
}

run "state_is_encrypted_with_its_key" {
  assert {
    condition     = google_storage_bucket.state.encryption[0].default_kms_key_name == google_kms_crypto_key.this["tfstate"].id
    error_message = "The state bucket uses the tfstate key."
  }

  assert {
    condition     = google_storage_bucket.state.versioning[0].enabled && google_storage_bucket.state.public_access_prevention == "enforced"
    error_message = "Versioned and never public."
  }
}

run "nodes_never_use_the_default_compute_account" {
  assert {
    condition     = alltrue([for m in google_project_iam_member.nodes : m.role == "roles/container.defaultNodeServiceAccount"])
    error_message = "Nodes get Google's least-privilege node role, nothing more."
  }
}

run "mlflow_logs_in_with_iam" {
  assert {
    condition     = toset([for m in google_project_iam_member.mlflow_sql : m.role]) == toset(["roles/cloudsql.client", "roles/cloudsql.instanceUser"])
    error_message = "MLflow connects through the Auth Proxy and logs in as itself."
  }
}

run "production_scopes_need_an_approver" {
  assert {
    condition = (
      github_repository_environment.infra["serving"].prevent_self_review &&
      github_repository_environment.infra["ml"].prevent_self_review &&
      !github_repository_environment.infra["training"].prevent_self_review &&
      length(github_repository_environment.infra["serving"].reviewers) == 1 &&
      length(github_repository_environment.infra["training"].reviewers) == 0 &&
      alltrue([for e in github_repository_environment.infra : !e.can_admins_bypass])
    )
    error_message = "infra-ml and infra-serving need a change approver who is not the author; nobody bypasses."
  }
}

run "main_has_a_merge_queue_and_code_owners" {
  assert {
    condition = (
      github_repository_ruleset.infra_main.rules[0].pull_request[0].require_code_owner_review &&
      github_repository_ruleset.infra_main.rules[0].merge_queue[0].max_entries_to_merge == 1
    )
    error_message = "Code owners approve their paths; the queue merges one tested change at a time."
  }
}

run "data_access_is_audited" {
  assert {
    condition = alltrue([
      for a in google_project_iam_audit_config.data_access :
      toset([for c in a.audit_log_config : c.log_type]) == toset(["ADMIN_READ", "DATA_READ", "DATA_WRITE"])
    ])
    error_message = "Reads and writes of state, data, secrets and keys are logged."
  }
}
