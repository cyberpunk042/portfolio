# Unit tests: `terraform test` from serving/platform, against mock providers.
mock_provider "google" {
  mock_data "google_container_cluster" {
    defaults = {
      control_plane_endpoints_config = [{
        dns_endpoint_config = [{ endpoint = "gke-0123456789abcdef.northamerica-northeast1.gke.goog", allow_external_traffic = true, enable_k8s_certs_via_dns = false, enable_k8s_tokens_via_dns = true }]
        ip_endpoints_config = [{ enabled = false }]
      }]
    }
  }
}

mock_provider "kubernetes" {}
mock_provider "helm" {}

variables {
  projects = {
    security = { id = "acme-ml-security", number = "111111111111" }
    ml       = { id = "acme-ml", number = "222222222222" }
    training = { id = "acme-ml-training", number = "333333333333" }
    serving  = { id = "acme-ml-serving", number = "444444444444" }
  }
  ml_repository     = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  runner_app        = { id = "654321", installation_id = "3210987" }
  gitops_repository = "platform-deployments"
}

run "namespaces_match_the_gitops_layout" {
  assert {
    condition     = local.namespace == { staging = "churn-staging", production = "churn-production" }
    error_message = "apps/churn/overlays/<env> → churn-<env>."
  }

  assert {
    condition     = alltrue([for sa in kubernetes_service_account_v1.predictor : sa.metadata[0].name == "churn-predictor" && !sa.automount_service_account_token])
    error_message = "The predictor account the InferenceService names, without a token."
  }
}

run "deploy_runners_get_inferenceservices_and_nothing_more" {
  assert {
    condition = alltrue([
      for r in kubernetes_role_v1.isvc_reader :
      toset(r.rule[0].api_groups) == toset(["serving.kserve.io"]) && toset(r.rule[0].resources) == toset(["inferenceservices"]) && toset(r.rule[0].verbs) == toset(["get"]) && length(r.rule) == 1
    ])
    error_message = "get on inferenceservices, in the two model namespaces."
  }

  assert {
    condition     = alltrue([for b in kubernetes_role_binding_v1.isvc_reader : b.subject[0].name == "runner" && b.subject[0].namespace == "arc-runners"])
    error_message = "Bound to the runner Pods' account."
  }
}

run "argo_cd_may_only_create_inferenceservices_for_models" {
  assert {
    condition = (
      yamldecode(helm_release.argocd_apps.values[0]).projects.ml.namespaceResourceWhitelist == [{ group = "serving.kserve.io", kind = "InferenceService" }] &&
      yamldecode(helm_release.argocd_apps.values[0]).projects.ml.clusterResourceWhitelist == [] &&
      yamldecode(helm_release.argocd_apps.values[0]).projects.ml.sourceRepos == ["https://github.com/acme/platform-deployments.git"]
    )
    error_message = "The ml project: the GitOps repository, InferenceServices, the model namespaces."
  }

  assert {
    condition     = yamldecode(helm_release.argocd_apps.values[0]).applicationsets.churn.generators[0].git.directories[0].path == "apps/churn/overlays/*"
    error_message = "One Application per overlay."
  }

  assert {
    condition     = yamldecode(helm_release.argocd.values[0]).configs.cm["admin.enabled"] == false && yamldecode(helm_release.argocd.values[0]).server.service.type == "ClusterIP"
    error_message = "No Argo CD password, no exposed UI."
  }
}

run "everything_is_recorded_in_the_release_namespace" {
  assert {
    condition = alltrue([
      for ns in [helm_release.argocd.namespace, helm_release.argocd_apps.namespace] : ns == "terraform-releases"
    ])
    error_message = "Release records live in terraform-releases, the one namespace the plan identity reads Secrets in."
  }
}
