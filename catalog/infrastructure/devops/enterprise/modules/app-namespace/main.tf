# The namespace belongs to the platform, not to the release: Argo CD can
# edit what is inside it (AmazonEKSEditPolicy, namespace scope), but cannot
# create, relabel or delete it, so these guardrails hold whatever the GitOps
# repository says.
resource "kubernetes_namespace_v1" "this" {
  metadata {
    name = var.name

    # Pod Security Admission, "restricted" profile: non-root, no privilege
    # escalation, all capabilities dropped, RuntimeDefault seccomp. The
    # pipeline's base Deployment (gitops-repo/apps/<service>/base) complies.
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
    }
  }
}

resource "kubernetes_resource_quota_v1" "this" {
  metadata {
    name      = "${var.name}-quota"
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }

  spec {
    hard = var.quota
  }
}

# Defaults for any container that sets no requests or limits, so the quota
# never rejects a pod for an omission (for example a debugging pod).
resource "kubernetes_limit_range_v1" "this" {
  metadata {
    name      = "${var.name}-defaults"
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }

  spec {
    limit {
      type = "Container"
      default_request = {
        cpu    = "100m"
        memory = "128Mi"
      }
      default = {
        memory = "256Mi"
      }
    }
  }
}
