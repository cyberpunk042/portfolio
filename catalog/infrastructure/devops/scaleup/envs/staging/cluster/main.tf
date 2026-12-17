# Platform-owned Kubernetes objects: the namespace the pipeline deploys into
# (the deploy role can edit it, not create it), its Pod Security level and
# its resource share. Workloads are Helm's.
module "app_namespace" {
  source = "../../../modules/app-namespace"

  name = "app"
  # Staging runs one replica; a small share is enough.
  quota = {
    "requests.cpu"    = "2"
    "requests.memory" = "4Gi"
    "limits.memory"   = "8Gi"
    "pods"            = "20"
  }
}
