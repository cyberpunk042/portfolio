module "gitops" {
  source = "../../../modules/gitops"

  environment           = "staging"
  services              = yamldecode(file("${path.root}/../../../services.yaml")).services
  cluster_arn           = data.aws_eks_cluster.this.arn
  github_connection_arn = data.aws_codestarconnections_connection.github.arn
  gitops_repository     = { owner = var.gitops_repository.owner, name = var.gitops_repository.name }

  # Each service namespace's share of the cluster.
  quota = {
    "requests.cpu"    = "2"
    "requests.memory" = "4Gi"
    "limits.memory"   = "8Gi"
    "pods"            = "20"
  }
}
