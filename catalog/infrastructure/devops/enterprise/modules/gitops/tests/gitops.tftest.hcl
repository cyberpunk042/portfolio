mock_provider "kubernetes" {}

variables {
  environment           = "production"
  services              = ["web", "api"]
  cluster_arn           = "arn:aws:eks:ca-central-1:555566667777:cluster/platform-production"
  github_connection_arn = "arn:aws:codeconnections:ca-central-1:555566667777:connection/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
  gitops_repository     = { owner = "acme", name = "platform-deployments" }
  quota                 = { "requests.cpu" = "8", "pods" = "100" }
}

run "argo_reads_git_through_the_connection" {
  assert {
    condition     = output.repository_url == "https://codeconnections.ca-central-1.amazonaws.com/git-http/555566667777/ca-central-1/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b/acme/platform-deployments.git"
    error_message = "The repository URL must follow the CodeConnections git-http format."
  }

  assert {
    condition     = kubernetes_manifest.project.manifest.spec.sourceRepos == [output.repository_url]
    error_message = "The project accepts the GitOps repository and nothing else."
  }
}

run "the_cluster_is_registered_by_arn" {
  assert {
    condition     = kubernetes_secret_v1.cluster.data.server == "arn:aws:eks:ca-central-1:555566667777:cluster/platform-production"
    error_message = "The managed capability addresses clusters by ARN."
  }

  assert {
    condition     = kubernetes_secret_v1.cluster.metadata[0].labels["argocd.argoproj.io/secret-type"] == "cluster" && kubernetes_secret_v1.cluster.data.project == "production"
    error_message = "A cluster Secret, bound to the environment's project."
  }
}

run "the_project_fences_destinations_and_kinds" {
  assert {
    condition = toset([for d in kubernetes_manifest.project.manifest.spec.destinations : d.namespace]) == toset(["web-production", "api-production"]) && alltrue([
      for d in kubernetes_manifest.project.manifest.spec.destinations : d.name == "in-cluster"
    ])
    error_message = "Applications may target the services' namespaces on this cluster only."
  }

  assert {
    condition     = length(kubernetes_manifest.project.manifest.spec.clusterResourceWhitelist) == 0
    error_message = "No cluster-scoped object may be deployed."
  }

  assert {
    condition = !anytrue([
      for k in kubernetes_manifest.project.manifest.spec.namespaceResourceWhitelist : contains(["Role", "RoleBinding", "ResourceQuota", "LimitRange", "Secret"], k.kind)
    ])
    error_message = "RBAC, quotas and Secrets are not the applications' to deploy."
  }
}

run "the_applicationset_follows_the_pipeline_layout" {
  assert {
    condition     = kubernetes_manifest.applicationset.manifest.spec.generators[0].git.directories[0].path == "apps/*/overlays/production"
    error_message = "Each environment reads its own overlays only."
  }

  assert {
    condition     = kubernetes_manifest.applicationset.manifest.spec.template.spec.destination.name == "in-cluster"
    error_message = "Destination by name: the capability does not support kubernetes.default.svc."
  }

  assert {
    condition     = !contains(keys(kubernetes_manifest.applicationset.manifest.spec.template.spec.syncPolicy), "syncOptions")
    error_message = "No CreateNamespace: namespaces are the platform's."
  }
}

run "one_namespace_per_service" {
  assert {
    condition     = { for s, ns in module.namespace : s => ns.name } == { web = "web-production", api = "api-production" }
    error_message = "One platform-owned namespace per service, <service>-<env>."
  }
}

run "bad_service_names_are_refused" {
  command = plan

  variables {
    services = ["Web_App"]
  }

  expect_failures = [var.services]
}
