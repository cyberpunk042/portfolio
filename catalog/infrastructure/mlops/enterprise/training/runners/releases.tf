# -----------------------------------------------------------------------------
# Helm keeps each release's record (chart, values, manifest) as a Secret in
# the release's namespace. Every release of this root is recorded here, in a
# namespace that holds nothing else, and the plan identity may read Secrets
# here only: pull-request plans can refresh the releases without being able
# to read any credential (README §4).
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "releases" {
  metadata {
    name = "terraform-releases"
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
    }
  }
}

resource "kubernetes_role_v1" "release_reader" {
  metadata {
    name      = "release-reader"
    namespace = kubernetes_namespace_v1.releases.metadata[0].name
  }

  rule {
    api_groups = [""]
    resources  = ["secrets"]
    verbs      = ["get", "list"]
  }
}

# A Google service account is a Kubernetes user named by its email.
resource "kubernetes_role_binding_v1" "release_reader" {
  metadata {
    name      = "release-reader"
    namespace = kubernetes_namespace_v1.releases.metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.release_reader.metadata[0].name
  }

  subject {
    api_group = "rbac.authorization.k8s.io"
    kind      = "User"
    name      = "tf-plan@${var.projects.security.id}.iam.gserviceaccount.com"
  }
}
