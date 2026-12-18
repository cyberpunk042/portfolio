# -----------------------------------------------------------------------------
# The model's namespaces, one per environment, and what lives in them before
# Argo CD syncs anything: service accounts and the deploy runners' read
# access. Argo CD may create only InferenceServices here (argocd.tf).
# -----------------------------------------------------------------------------
locals {
  environments = toset(["staging", "production"])
  namespace    = { for env in local.environments : env => "${var.app}-${env}" }
}

resource "kubernetes_namespace_v1" "app" {
  for_each = local.namespace

  metadata {
    name = each.value
    # Baseline is enforced: Knative and KServe add containers to the
    # predictor Pod that this stack does not control. Restricted is
    # reported, so a violation is visible.
    labels = {
      "pod-security.kubernetes.io/enforce" = "baseline"
      "pod-security.kubernetes.io/warn"    = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
    }
  }
}

# The predictor's identity (serviceAccountName in the InferenceService). No
# token, no Google Cloud role: the model is in the image.
resource "kubernetes_service_account_v1" "predictor" {
  for_each = local.namespace

  metadata {
    name      = "${var.app}-predictor"
    namespace = kubernetes_namespace_v1.app[each.key].metadata[0].name
  }

  automount_service_account_token = false
}

# The request-log exporter's identity: it writes one CSV a day to the
# inference bucket, the one grant it has (ml/platform/data.tf), through
# Workload Identity Federation for GKE. The exporter itself is a platform
# component delivered through GitOps (README §6.5).
resource "kubernetes_service_account_v1" "inference_exporter" {
  metadata {
    name      = "inference-exporter"
    namespace = kubernetes_namespace_v1.app["production"].metadata[0].name
  }

  automount_service_account_token = false
}

# The ml-deploy runners read the InferenceService of both environments
# (verify-staging, ml-canary): `get`, on that one resource type.
resource "kubernetes_role_v1" "isvc_reader" {
  for_each = local.namespace

  metadata {
    name      = "inferenceservice-reader"
    namespace = kubernetes_namespace_v1.app[each.key].metadata[0].name
  }

  rule {
    api_groups = ["serving.kserve.io"]
    resources  = ["inferenceservices"]
    verbs      = ["get"]
  }
}

resource "kubernetes_role_binding_v1" "isvc_reader" {
  for_each = local.namespace

  metadata {
    name      = "ml-deploy-runner"
    namespace = kubernetes_namespace_v1.app[each.key].metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.isvc_reader[each.key].metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = module.arc.runner_service_account.name
    namespace = module.arc.runner_service_account.namespace
  }
}
