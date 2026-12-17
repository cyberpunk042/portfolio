module "gitops" {
  source = "../../../modules/gitops"

  environment           = "production"
  services              = yamldecode(file("${path.root}/../../../services.yaml")).services
  cluster_arn           = data.aws_eks_cluster.this.arn
  github_connection_arn = data.aws_codestarconnections_connection.github.arn
  gitops_repository     = { owner = var.gitops_repository.owner, name = var.gitops_repository.name }

  # Each service namespace's share of the cluster.
  quota = {
    "requests.cpu"    = "8"
    "requests.memory" = "16Gi"
    "limits.memory"   = "32Gi"
    "pods"            = "100"
  }
}
