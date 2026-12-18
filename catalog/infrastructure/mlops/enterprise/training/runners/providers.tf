provider "google" {
  project = var.projects.training.id
  region  = var.region

  default_labels = {
    managed-by = "terraform"
    stack      = "mlops-enterprise"
    root       = "training-runners"
  }
}

# The cluster's DNS-based endpoint, with the caller's Google OAuth token:
# GKE checks IAM (container.admin for the apply identity, container.viewer
# for the plan identity) before the Kubernetes API sees the request. The
# endpoint presents a certificate from a public CA, so no cluster CA is
# configured. Created by training/cluster, applied first.
data "google_client_config" "this" {}

data "google_container_cluster" "this" {
  project  = var.projects.training.id
  name     = "training"
  location = var.region
}

locals {
  cluster_host = "https://${data.google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint}"
}

provider "kubernetes" {
  host  = local.cluster_host
  token = data.google_client_config.this.access_token
}

provider "helm" {
  kubernetes = {
    host  = local.cluster_host
    token = data.google_client_config.this.access_token
  }
}
