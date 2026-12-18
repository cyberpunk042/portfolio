# -----------------------------------------------------------------------------
# Argo CD, the one add-on Terraform installs here (iac-design §6.7): it
# installs the others. Two projects decide what it may do.
#
#   ml        apps/<app>/overlays/{staging,production} of the GitOps
#             repository → InferenceServices in <app>-staging and
#             <app>-production, nothing else. The pipeline writes these
#             paths (a GitHub App commit); Argo CD syncs them.
#   platform  platform/serving of the same repository → the add-ons the
#             pipeline relies on (Knative, KServe, cert-manager, the
#             Prometheus operator), cluster-wide. Changes there are the
#             platform team's, reviewed in the GitOps repository.
#
# No Argo CD password exists: the admin account is disabled and there is no
# SSO. People use `argocd --core`, which goes through the Kubernetes API and
# therefore through IAM (README §7).
# -----------------------------------------------------------------------------
locals {
  gitops_url     = "https://github.com/${var.ml_repository.owner}/${var.gitops_repository}.git"
  in_cluster     = "https://kubernetes.default.svc"
  argo_namespace = "argocd"
}

resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = local.argo_namespace
    labels = {
      "pod-security.kubernetes.io/enforce" = "baseline"
      "pod-security.kubernetes.io/warn"    = "restricted"
    }
  }
}

resource "helm_release" "argocd" {
  name       = "argocd"
  namespace  = kubernetes_namespace_v1.releases.metadata[0].name
  repository = "oci://ghcr.io/argoproj/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd.chart_version

  atomic          = true
  cleanup_on_fail = true
  max_history     = 5
  timeout         = 900

  values = [yamlencode({
    namespaceOverride = kubernetes_namespace_v1.argocd.metadata[0].name
    configs = {
      cm = {
        "admin.enabled" = false
      }
    }
    dex           = { enabled = false }
    notifications = { enabled = false }
    # No Ingress, no LoadBalancer: the UI and API are not exposed.
    server = {
      service = { type = "ClusterIP" }
    }
  })]
}

resource "helm_release" "argocd_apps" {
  name       = "argocd-apps"
  namespace  = kubernetes_namespace_v1.releases.metadata[0].name
  repository = "oci://ghcr.io/argoproj/argo-helm"
  chart      = "argocd-apps"
  version    = var.argocd.apps_chart_version

  atomic          = true
  cleanup_on_fail = true
  max_history     = 5

  values = [yamlencode({
    projects = {
      ml = {
        namespace                  = local.argo_namespace
        description                = "The ${var.app} model, staging and production: InferenceServices only."
        sourceRepos                = [local.gitops_url]
        destinations               = [for ns in values(local.namespace) : { server = local.in_cluster, namespace = ns }]
        clusterResourceWhitelist   = []
        namespaceResourceWhitelist = [{ group = "serving.kserve.io", kind = "InferenceService" }]
      }
      platform = {
        namespace                = local.argo_namespace
        description              = "Platform add-ons of the serving cluster, from platform/serving."
        sourceRepos              = [local.gitops_url]
        destinations             = [{ server = local.in_cluster, namespace = "*" }]
        clusterResourceWhitelist = [{ group = "*", kind = "*" }]
      }
    }

    # One Application per overlay directory: apps/<app>/overlays/<env> →
    # <app>-<env>. A directory for any other environment produces an
    # Application the ml project refuses to sync.
    applicationsets = {
      (var.app) = {
        namespace         = local.argo_namespace
        goTemplate        = true
        goTemplateOptions = ["missingkey=error"]
        generators = [{
          git = {
            repoURL     = local.gitops_url
            revision    = "main"
            directories = [{ path = "apps/${var.app}/overlays/*" }]
          }
        }]
        template = {
          metadata = { name = "${var.app}-{{.path.basename}}" }
          spec = {
            project = "ml"
            source = {
              repoURL        = local.gitops_url
              targetRevision = "main"
              path           = "{{.path.path}}"
            }
            destination = { server = local.in_cluster, namespace = "${var.app}-{{.path.basename}}" }
            syncPolicy = {
              automated = { prune = true, selfHeal = true }
            }
          }
        }
      }
    }

    applications = {
      platform = {
        namespace = local.argo_namespace
        project   = "platform"
        source = {
          repoURL        = local.gitops_url
          targetRevision = "main"
          path           = "platform/serving"
        }
        destination = { server = local.in_cluster }
        syncPolicy = {
          # Self-heal, but never delete an add-on because a file vanished.
          automated   = { prune = false, selfHeal = true }
          syncOptions = ["ServerSideApply=true"]
        }
      }
    }
  })]

  depends_on = [helm_release.argocd, kubernetes_namespace_v1.app]
}
