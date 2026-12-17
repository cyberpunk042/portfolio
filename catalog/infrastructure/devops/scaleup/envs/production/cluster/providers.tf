# A separate root from production/platform: a provider configured from a cluster
# created in the same run cannot plan until the cluster exists, and every
# cluster change would re-plan the Kubernetes objects against an unknown API.
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      managed-by  = "terraform"
      stack       = "devops-scaleup"
      root        = "production/cluster"
      environment = "production"
    }
  }
}

data "aws_eks_cluster" "this" {
  name = "production"
}

# Short-lived token from the role running Terraform (`aws eks get-token`),
# which the cluster's access entries map: cluster admin for the apply role,
# view for the plan role.
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.this.name, "--region", var.region]
  }
}
