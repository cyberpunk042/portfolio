mock_provider "kubernetes" {}

variables {
  name = "web-staging"
}

run "restricted_pod_security_is_enforced" {
  assert {
    condition     = kubernetes_namespace_v1.this.metadata[0].labels["pod-security.kubernetes.io/enforce"] == "restricted"
    error_message = "The namespace must enforce the restricted Pod Security profile."
  }
}

run "quota_and_defaults_apply_to_the_namespace" {
  assert {
    condition     = kubernetes_resource_quota_v1.this.metadata[0].namespace == "web-staging" && kubernetes_limit_range_v1.this.metadata[0].namespace == "web-staging"
    error_message = "Quota and defaults must be created in the namespace."
  }

  assert {
    condition     = kubernetes_resource_quota_v1.this.spec[0].hard["requests.cpu"] == "4"
    error_message = "The default quota caps CPU requests."
  }
}
