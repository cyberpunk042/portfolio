# Platform-owned Kubernetes objects: the namespace the pipeline deploys into
# (the deploy role can edit it, not create it), its Pod Security level and
# its resource share. Workloads are Helm's.
module "app_namespace" {
  source = "../../../modules/app-namespace"

  name = "app"
  # The module's default share: three replicas, rolling updates, headroom.
}
