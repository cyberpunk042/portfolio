# Unit tests: `terraform test` from modules/arc, against mock providers.
mock_provider "google" {
  mock_resource "google_secret_manager_secret" {
    defaults = {
      id = "projects/acme-ml-training/secrets/mock"
    }
  }
}

mock_provider "kubernetes" {}
mock_provider "helm" {}

variables {
  project           = { id = "acme-ml-training", number = "222222222222" }
  region            = "northamerica-northeast1"
  kms_key           = "projects/acme-ml-security/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/training"
  release_namespace = "terraform-releases"
  github_config_url = "https://github.com/acme"
  github_app        = { id = "123456", installation_id = "7890123" }
  scale_set = {
    name   = "ml-training"
    group  = "ml-training"
    labels = ["self-hosted", "linux", "x64", "gpu"]
    max    = 4
  }
  runner = {
    image       = "northamerica-northeast1-docker.pkg.dev/acme-ml/ghcr/actions/actions-runner:2.339.1@sha256:c42d2486c3e48af611257202bf1616cceaa916d5b56d5a1c84a5a138d206e84f"
    limits      = { memory = "16Gi", "nvidia.com/gpu" = "1" }
    tolerations = [{ key = "nvidia.com/gpu", operator = "Exists", effect = "NoSchedule" }]
  }
}

run "private_key_never_passes_through_terraform" {
  command = plan

  assert {
    condition     = keys(google_secret_manager_secret_version.identifiers) == ["github_app_id", "github_app_installation_id"]
    error_message = "Terraform writes the identifiers only; the private key is added by an administrator."
  }

  assert {
    condition     = !strcontains(jsonencode(helm_release.scale_set.values), "private_key")
    error_message = "No credential in Helm values (they are stored in the release record)."
  }

  assert {
    condition     = alltrue([for s in google_secret_manager_secret.app : s.replication[0].user_managed[0].replicas[0].customer_managed_encryption[0].kms_key_name == var.kms_key && s.replication[0].user_managed[0].replicas[0].location == var.region])
    error_message = "The App's secrets are encrypted with the cluster's key, in the cluster's region."
  }
}

run "only_the_sync_account_reads_the_secrets" {
  command = plan

  assert {
    condition     = alltrue([for m in google_secret_manager_secret_iam_member.sync : m.member == "principal://iam.googleapis.com/projects/222222222222/locations/global/workloadIdentityPools/acme-ml-training.svc.id.goog/subject/ns/arc-runners/sa/arc-secret-sync" && m.role == "roles/secretmanager.secretAccessor"])
    error_message = "One Kubernetes service account, in this cluster's pool, may read the App's secrets."
  }

  assert {
    condition     = kubernetes_manifest.secret_sync.manifest.metadata.name == "arc-github-app" && length(kubernetes_manifest.secret_sync.manifest.spec.secretObject.data) == 3
    error_message = "The synchronised Secret is the one ARC reads, with its three keys."
  }
}

run "runners_are_isolated" {
  command = plan

  assert {
    condition     = kubernetes_namespace_v1.this["runners"].metadata[0].labels["pod-security.kubernetes.io/enforce"] == "restricted"
    error_message = "Runner Pods meet Pod Security restricted."
  }

  assert {
    condition     = !kubernetes_service_account_v1.runner.automount_service_account_token
    error_message = "Training runners get no Kubernetes token."
  }

  assert {
    condition     = tolist(kubernetes_network_policy_v1.runners_deny_ingress.spec[0].policy_types) == tolist(["Ingress"])
    error_message = "Nothing connects to a runner."
  }

  assert {
    condition     = yamldecode(helm_release.controller.values[0]).flags.watchSingleNamespace == "arc-runners"
    error_message = "The controller manages the runner namespace only."
  }
}

run "scale_set_matches_the_pipeline" {
  command = plan

  assert {
    condition = (
      yamldecode(helm_release.scale_set.values[0]).runnerGroup == "ml-training" &&
      yamldecode(helm_release.scale_set.values[0]).scaleSetLabels == ["self-hosted", "linux", "x64", "gpu"] &&
      yamldecode(helm_release.scale_set.values[0]).minRunners == 0
    )
    error_message = "runs-on: { group: ml-training, labels: [self-hosted, linux, x64, gpu] }, no idle runner."
  }

  assert {
    condition     = yamldecode(helm_release.scale_set.values[0]).template.spec.containers[0].resources.limits["nvidia.com/gpu"] == "1"
    error_message = "A training runner asks for a GPU, which brings up a GPU node."
  }

  assert {
    condition     = helm_release.scale_set.namespace == "terraform-releases" && helm_release.controller.namespace == "terraform-releases"
    error_message = "Release records live in the release namespace, away from the App's key."
  }
}

run "deploy_runners_may_call_the_api" {
  command = plan

  variables {
    runner = {
      image          = "northamerica-northeast1-docker.pkg.dev/acme-ml/ghcr/actions/actions-runner:2.339.1@sha256:c42d2486c3e48af611257202bf1616cceaa916d5b56d5a1c84a5a138d206e84f"
      kubernetes_api = true
    }
  }

  assert {
    condition     = kubernetes_service_account_v1.runner.automount_service_account_token
    error_message = "A deploy runner reads InferenceServices with its own token (RBAC in the calling root)."
  }
}

run "images_are_pinned" {
  command = plan

  variables {
    runner = { image = "ghcr.io/actions/actions-runner:latest" }
  }

  expect_failures = [var.runner]
}
