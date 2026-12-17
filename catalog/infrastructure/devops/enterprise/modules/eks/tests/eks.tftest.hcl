mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  name                     = "staging"
  kubernetes_version       = "1.36"
  deletion_protection      = false
  kms_key_arn              = "arn:aws:kms:ca-central-1:111122223333:key/00000000-0000-0000-0000-000000000000"
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  subnet_ids               = ["subnet-a", "subnet-b", "subnet-c"]
  admin_principal_arns     = ["arn:aws:iam::111122223333:role/terraform/terraform-apply-staging"]
  viewer_principal_arns    = ["arn:aws:iam::111122223333:role/terraform/terraform-plan"]
  deployers = {
    app = {
      principal_arn = "arn:aws:iam::111122223333:role/platform/deploy-staging"
      namespaces    = ["app"]
    }
  }
}

run "auto_mode_with_access_entries_only" {
  assert {
    condition     = aws_eks_cluster.this.compute_config[0].enabled && aws_eks_cluster.this.compute_config[0].node_role_arn == aws_iam_role.node.arn
    error_message = "EKS Auto Mode must be enabled with the module's node role."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API" && !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "Access entries only, and no implicit admin for the creator."
  }
}

run "secrets_and_logs_are_encrypted" {
  assert {
    condition     = aws_eks_cluster.this.encryption_config[0].provider[0].key_arn == var.kms_key_arn && contains(aws_eks_cluster.this.encryption_config[0].resources, "secrets")
    error_message = "Kubernetes secrets must be envelope-encrypted with the platform key."
  }

  assert {
    condition     = length(aws_eks_cluster.this.enabled_cluster_log_types) == 5 && aws_cloudwatch_log_group.cluster.kms_key_id == var.kms_key_arn
    error_message = "All five control-plane log types, in an encrypted group."
  }
}

run "deployers_are_namespace_scoped" {
  assert {
    condition     = aws_eks_access_policy_association.deployer["app"].access_scope[0].type == "namespace"
    error_message = "A deployer's access must be namespace-scoped."
  }

  assert {
    condition     = aws_eks_access_policy_association.deployer["app"].access_scope[0].namespaces == toset(["app"])
    error_message = "A deployer edits its own namespaces only."
  }

  assert {
    condition     = endswith(aws_eks_access_policy_association.deployer["app"].policy_arn, "/AmazonEKSEditPolicy")
    error_message = "Deployers get Edit, never Admin or ClusterAdmin."
  }
}

run "only_listed_principals_are_cluster_admins" {
  assert {
    condition     = keys(aws_eks_access_policy_association.admin) == ["arn:aws:iam::111122223333:role/terraform/terraform-apply-staging"]
    error_message = "Cluster admin is granted to the listed principals only."
  }
}

run "roles_carry_the_platform_boundary" {
  assert {
    condition     = aws_iam_role.cluster.permissions_boundary == var.permissions_boundary_arn && aws_iam_role.node.permissions_boundary == var.permissions_boundary_arn
    error_message = "Every role the platform creates must carry the permissions boundary."
  }
}

run "stays_on_standard_support" {
  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    error_message = "Extended support must be a decision, not a default."
  }
}

run "rejects_a_patch_version" {
  command = plan

  variables {
    kubernetes_version = "1.36.2"
  }

  expect_failures = [var.kubernetes_version]
}

run "viewers_read_without_secrets" {
  assert {
    condition = alltrue([
      for a in aws_eks_access_policy_association.viewer :
      endswith(a.policy_arn, "/AmazonEKSViewPolicy") && a.access_scope[0].type == "cluster"
    ]) && length(aws_eks_access_policy_association.viewer) == 1
    error_message = "The plan role gets AmazonEKSViewPolicy (no Secrets), nothing more."
  }
}

run "api_endpoint_is_private_only" {
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_private_access && !aws_eks_cluster.this.vpc_config[0].endpoint_public_access
    error_message = "Enterprise clusters have no public API endpoint."
  }

  assert {
    condition     = aws_cloudwatch_log_group.cluster.retention_in_days >= 365
    error_message = "Control-plane (audit) logs are kept at least a year."
  }
}

run "secret_reads_are_scoped_to_listed_namespaces" {
  variables {
    viewer_secret_namespaces = ["argocd"]
  }

  assert {
    condition = alltrue([
      for a in aws_eks_access_policy_association.viewer_secrets :
      endswith(a.policy_arn, "/AmazonEKSAdminViewPolicy") && a.access_scope[0].type == "namespace" && a.access_scope[0].namespaces == toset(["argocd"])
    ]) && length(aws_eks_access_policy_association.viewer_secrets) == 1
    error_message = "Viewers read Secrets in the listed namespaces only."
  }
}

run "no_secret_reads_by_default" {
  assert {
    condition     = length(aws_eks_access_policy_association.viewer_secrets) == 0
    error_message = "Without listed namespaces, viewers read no Secret."
  }
}

run "api_clients_reach_443_only" {
  variables {
    api_client_security_group_ids = { runner = "sg-0123456789abcdef0" }
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.api_clients["runner"].from_port == 443 &&
      aws_vpc_security_group_ingress_rule.api_clients["runner"].to_port == 443 &&
      aws_vpc_security_group_ingress_rule.api_clients["runner"].referenced_security_group_id == "sg-0123456789abcdef0"
    )
    error_message = "API clients get port 443 from their own security group, nothing else."
  }
}
