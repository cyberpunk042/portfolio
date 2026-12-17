data "aws_partition" "current" {}

# Created before the cluster so it gets a retention and the platform key;
# otherwise EKS creates it with neither.
resource "aws_cloudwatch_log_group" "cluster" {
  #checkov:skip=CKV_AWS_338:Operational logs, 90 days by default (var.log_retention_days). Long-term retention is the log archive's job (DevSecOps Scale-up).
  name              = "/aws/eks/${var.name}/cluster"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

# Accepted: the API endpoint is public so GitHub-hosted runners can deploy.
# Every request is still authenticated by IAM and authorised by access
# entries; restrict var.public_access_cidrs when CI has known addresses.
# The Enterprise tier uses a private endpoint and in-VPC runners.
#trivy:ignore:AWS-0040
#trivy:ignore:AWS-0041
resource "aws_eks_cluster" "this" {
  #checkov:skip=CKV_AWS_38:Public endpoint for GitHub-hosted runners, IAM-authenticated; see above.
  #checkov:skip=CKV_AWS_39:Public endpoint for GitHub-hosted runners, IAM-authenticated; see above.
  #checkov:skip=CKV_AWS_339:Checkov 3.4.15's list ends at 1.35; 1.36 is in EKS standard support (released 2026-06-02). Validation keeps a minor version only.
  name     = var.name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  # EKS Auto Mode: AWS runs nodes, storage and load balancing; the platform
  # team runs no node groups and no add-on upgrades.
  bootstrap_self_managed_addons = false
  deletion_protection           = var.deletion_protection
  # All five: the scheduler and controller manager logs are what explain
  # a pod that never starts or a node that never joins.
  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  access_config {
    # Access entries only (no aws-auth ConfigMap), and the identity that
    # creates the cluster gets no implicit admin: access is declared below.
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  compute_config {
    enabled       = true
    node_pools    = ["general-purpose", "system"]
    node_role_arn = aws_iam_role.node.arn
  }

  kubernetes_network_config {
    elastic_load_balancing {
      enabled = true
    }
  }

  storage_config {
    block_storage {
      enabled = true
    }
  }

  encryption_config {
    resources = ["secrets"]
    provider {
      key_arn = var.kms_key_arn
    }
  }

  # Stay on standard support: extended support is billed per cluster-hour
  # and only postpones the upgrade.
  upgrade_policy {
    support_type = "STANDARD"
  }

  vpc_config {
    subnet_ids              = var.subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = var.public_access_cidrs
  }

  depends_on = [
    aws_cloudwatch_log_group.cluster,
    aws_iam_role_policy_attachment.cluster,
    aws_iam_role_policy.cluster_kms,
  ]
}
