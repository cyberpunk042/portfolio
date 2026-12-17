# What Argo CD needs inside the cluster before it can deploy anything, and
# the guardrails around what it deploys:
#
#   namespaces      <service>-<env>, created here: Argo CD cannot create
#                   namespaces (its access is Edit in these namespaces only)
#   cluster         the local cluster registered by ARN, bound to one project
#   AppProject      one source repository, these namespaces, application
#                   kinds only
#   ApplicationSet  one Application per apps/<service>/overlays/<env>
#
# Everything below is ordinary Kubernetes API objects, applied by the
# environment's terraform-apply role from the in-VPC runner.
locals {
  namespaces = { for s in var.services : s => "${s}-${var.environment}" }

  # Argo CD reads GitHub through CodeConnections: the repository URL names
  # the connection, and no Git credential is stored in the cluster.
  #   https://codeconnections.<region>.amazonaws.com/git-http/<account>/<region>/<connection-id>/<owner>/<repo>.git
  connection     = regex("^arn:[^:]+:[^:]+:(?P<region>[^:]+):(?P<account>[0-9]{12}):connection/(?P<id>.+)$", var.github_connection_arn)
  repository_url = "https://codeconnections.${local.connection.region}.amazonaws.com/git-http/${local.connection.account}/${local.connection.region}/${local.connection.id}/${var.gitops_repository.owner}/${var.gitops_repository.name}.git"

  cluster_name = "in-cluster"
}

module "namespace" {
  source   = "../app-namespace"
  for_each = local.namespaces

  name  = each.value
  quota = var.quota
}

# The managed capability does not register the cluster it runs on. The
# Secret holds a name and an ARN, no credential: Argo CD reaches the API
# through AWS, with the capability role's access entry.
resource "kubernetes_secret_v1" "cluster" {
  metadata {
    name      = local.cluster_name
    namespace = "argocd"
    labels = {
      "argocd.argoproj.io/secret-type" = "cluster"
    }
  }

  data = {
    name   = local.cluster_name
    server = var.cluster_arn
    # Only Applications of this project may target the cluster.
    project = var.environment
  }
}

# Built as locals so they can be rendered offline (terraform console) and
# validated against the Argo CD CRD schemas, and asserted in tests.
locals {
  project_manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "AppProject"
    metadata = {
      name      = var.environment
      namespace = "argocd"
    }
    spec = {
      description = "Applications of the ${var.environment} environment, from ${var.gitops_repository.owner}/${var.gitops_repository.name}."
      # Required by the EKS capability: where Applications of this project
      # may be defined.
      sourceNamespaces = ["argocd"]
      sourceRepos      = [local.repository_url]
      destinations = [for ns in values(local.namespaces) : {
        name      = local.cluster_name
        namespace = ns
      }]
      # No cluster-scoped object, and in the namespaces only the kinds an
      # application is made of: no Role, RoleBinding, ResourceQuota or
      # LimitRange, which are the platform's.
      clusterResourceWhitelist = []
      namespaceResourceWhitelist = [
        { group = "", kind = "ConfigMap" },
        { group = "", kind = "Service" },
        { group = "", kind = "ServiceAccount" },
        { group = "apps", kind = "Deployment" },
        { group = "autoscaling", kind = "HorizontalPodAutoscaler" },
        { group = "networking.k8s.io", kind = "Ingress" },
        { group = "policy", kind = "PodDisruptionBudget" },
      ]
      # Report objects in these namespaces that Git does not declare.
      orphanedResources = { warn = true }
    }
  }

  applicationset_manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "ApplicationSet"
    metadata = {
      name      = "apps-${var.environment}"
      namespace = "argocd"
    }
    spec = {
      goTemplate        = true
      goTemplateOptions = ["missingkey=error"]
      generators = [{
        git = {
          repoURL     = local.repository_url
          revision    = "main"
          directories = [{ path = "apps/*/overlays/${var.environment}" }]
        }
      }]
      template = {
        metadata = {
          name   = "{{ index .path.segments 1 }}-${var.environment}"
          labels = { environment = var.environment }
        }
        spec = {
          project = var.environment
          source = {
            repoURL        = local.repository_url
            targetRevision = "main"
            path           = "{{ .path.path }}"
          }
          # By name: the capability does not support kubernetes.default.svc.
          destination = {
            name      = local.cluster_name
            namespace = "{{ index .path.segments 1 }}-${var.environment}"
          }
          syncPolicy = {
            automated = {
              prune    = true
              selfHeal = true # drift is reverted to what Git says
            }
            # No CreateNamespace: a directory for a service that is not in
            # services.yaml has no namespace and no permission, and fails
            # to sync instead of creating one.
            retry = {
              limit   = 3
              backoff = { duration = "30s", factor = 2, maxDuration = "5m" }
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_manifest" "project" {
  manifest = local.project_manifest
}

resource "kubernetes_manifest" "applicationset" {
  manifest = local.applicationset_manifest

  depends_on = [kubernetes_manifest.project, kubernetes_secret_v1.cluster, module.namespace]
}
