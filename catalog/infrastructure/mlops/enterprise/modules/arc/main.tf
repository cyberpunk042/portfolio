# -----------------------------------------------------------------------------
# Actions Runner Controller (ARC) and one runner scale set.
#
#   arc-system   controller + listener: talk to GitHub, create runner Pods
#   arc-runners  one ephemeral Pod per job, deleted when the job ends;
#                Pod Security "restricted", no inbound traffic
#
# Both Helm releases are recorded in the release namespace, not next to the
# workloads (namespaceOverride): the plan identity reads release records
# without being able to read the App's key (README §4).
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "this" {
  for_each = {
    # The controller's listener Pod is created by the controller from its
    # own template: baseline is enforced, restricted is reported.
    controller = { name = local.ns.controller, enforce = "baseline" }
    runners    = { name = local.ns.runners, enforce = "restricted" }
  }

  metadata {
    name = each.value.name
    labels = {
      "pod-security.kubernetes.io/enforce" = each.value.enforce
      "pod-security.kubernetes.io/warn"    = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
    }
  }
}

# Runner Pods accept no connection: a job reaches out, nothing reaches in.
resource "kubernetes_network_policy_v1" "runners_deny_ingress" {
  metadata {
    name      = "deny-ingress"
    namespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress"]
  }
}

# The identity of every runner Pod. No IAM role names it, so it has no
# Google Cloud access: jobs get credentials from GitHub OIDC, one job at a
# time. A token is mounted only for runners whose jobs call the Kubernetes
# API, and RBAC (in the calling root) decides what it may do.
resource "kubernetes_service_account_v1" "runner" {
  metadata {
    name      = local.runner_sa
    namespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
  }

  automount_service_account_token = var.runner.kubernetes_api
}

resource "helm_release" "controller" {
  name       = "arc"
  namespace  = var.release_namespace
  repository = local.chart_repository
  chart      = "gha-runner-scale-set-controller"
  version    = var.controller.chart_version

  atomic          = true
  cleanup_on_fail = true
  max_history     = 5

  values = [yamlencode({
    namespaceOverride = kubernetes_namespace_v1.this["controller"].metadata[0].name
    image = {
      repository = var.controller.image
      tag        = var.controller.tag
    }
    serviceAccount = {
      create = true
      name   = local.controller_sa
    }
    # The controller manages runners in one namespace, not cluster-wide.
    flags = {
      watchSingleNamespace = kubernetes_namespace_v1.this["runners"].metadata[0].name
    }
    podSecurityContext = {
      runAsNonRoot   = true
      seccompProfile = { type = "RuntimeDefault" }
    }
    securityContext = {
      allowPrivilegeEscalation = false
      capabilities             = { drop = ["ALL"] }
      readOnlyRootFilesystem   = true
    }
  })]
}

resource "helm_release" "scale_set" {
  name       = var.scale_set.name
  namespace  = var.release_namespace
  repository = local.chart_repository
  chart      = "gha-runner-scale-set"
  version    = var.controller.chart_version

  atomic          = true
  cleanup_on_fail = true
  max_history     = 5

  values = [yamlencode({
    namespaceOverride  = kubernetes_namespace_v1.this["runners"].metadata[0].name
    githubConfigUrl    = var.github_config_url
    githubConfigSecret = local.github_secret # synchronised from Secret Manager
    runnerGroup        = var.scale_set.group
    runnerScaleSetName = var.scale_set.name
    scaleSetLabels     = var.scale_set.labels
    minRunners         = var.scale_set.min
    maxRunners         = var.scale_set.max

    # The controller watches this namespace only, so the chart is told
    # which account to bind (chart values: controllerServiceAccount).
    controllerServiceAccount = {
      namespace = kubernetes_namespace_v1.this["controller"].metadata[0].name
      name      = local.controller_sa
    }

    template = {
      spec = {
        serviceAccountName = kubernetes_service_account_v1.runner.metadata[0].name
        nodeSelector       = var.runner.node_selector
        tolerations = [for t in var.runner.tolerations : {
          for k, v in { key = t.key, operator = t.operator, value = t.value, effect = t.effect } : k => v if v != null
        }]
        securityContext = {
          runAsNonRoot   = true
          seccompProfile = { type = "RuntimeDefault" }
        }
        containers = [{
          name    = "runner"
          image   = var.runner.image
          command = ["/home/runner/run.sh"]
          resources = {
            requests = var.runner.requests
            limits   = var.runner.limits
          }
          securityContext = {
            runAsNonRoot             = local.restricted.runAsNonRoot
            runAsUser                = local.restricted.runAsUser
            allowPrivilegeEscalation = local.restricted.allowPrivilegeEscalation
            capabilities             = local.restricted.capabilities
            seccompProfile           = local.restricted.seccompProfile
          }
        }]
      }
    }
  })]

  # The controller's CRDs first, and the App's credentials before the
  # listener starts asking GitHub for jobs.
  depends_on = [helm_release.controller, kubernetes_manifest.secret_sync]
}
