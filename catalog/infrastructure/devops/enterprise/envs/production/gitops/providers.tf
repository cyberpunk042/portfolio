# A separate root from production/platform: a provider configured from a cluster
# created in the same run cannot plan until the cluster exists. This root
# runs on the in-VPC runner (the API endpoint is private) with the production
# account's terraform-plan or terraform-apply, chained from the hub.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.accounts.production]

  default_tags {
    tags = {
      managed-by  = "terraform"
      stack       = "devops-enterprise"
      root        = "envs/production/gitops"
      environment = "production"
    }
  }
}

data "aws_eks_cluster" "this" {
  name = "platform-production"
}

data "aws_codestarconnections_connection" "github" {
  name = "github"
}

# Short-lived token from the role running Terraform (`aws eks get-token`),
# which the cluster's access entries map: cluster admin for the apply role;
# view, plus the Secrets of `argocd`, for the plan role.
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.this.name, "--region", var.region]
  }
}
