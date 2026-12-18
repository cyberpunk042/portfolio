# Unit tests: `terraform test` from training/runners, against mock providers.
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
  ml_repository = { owner = "acme", name = "churn-model", owner_id = 1111, id = 3333 }
  runner_app    = { id = "123456", installation_id = "7890123" }
}

run "plan_identity_reads_release_records_only" {
  command = plan

  assert {
    condition     = kubernetes_role_binding_v1.release_reader.subject[0].name == "tf-plan@acme-ml-security.iam.gserviceaccount.com" && kubernetes_role_binding_v1.release_reader.metadata[0].namespace == "terraform-releases"
    error_message = "tf-plan reads Secrets in terraform-releases, nowhere else."
  }

  assert {
    condition     = toset(kubernetes_role_v1.release_reader.rule[0].verbs) == toset(["get", "list"])
    error_message = "Read only."
  }
}

run "runners_register_where_the_pipeline_looks" {
  command = plan

  assert {
    condition     = module.arc.namespaces == { controller = "arc-system", runners = "arc-runners" }
    error_message = "One controller and one runner namespace."
  }
}
