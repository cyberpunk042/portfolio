# Argo CD as an EKS capability: AWS runs and upgrades it, outside the
# cluster, and reaches the private API itself. Users sign in through IAM
# Identity Center; Git is read through the account's CodeConnections
# connection, so no Git token or Argo CD admin password exists anywhere.

# The trust policy the EKS guide documents for capability roles.
resource "aws_iam_role" "argocd" {
  name                 = local.argocd_role_name
  path                 = "/platform/"
  description          = "Argo CD capability of ${local.name}."
  permissions_boundary = local.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "capabilities.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

# Its only AWS permission: reading GitHub through the connection.
resource "aws_iam_role_policy" "argocd" {
  name = "use-github-connection"
  role = aws_iam_role.argocd.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "UseConnection"
      Effect   = "Allow"
      Action   = "codeconnections:UseConnection"
      Resource = data.aws_codestarconnections_connection.github.arn
    }]
  })
}

resource "aws_eks_capability" "argocd" {
  cluster_name    = module.eks.name
  capability_name = "argocd"
  type            = "ARGOCD"
  role_arn        = aws_iam_role.argocd.arn
  # Deleting the capability leaves what it deployed running: removing
  # Argo CD must never remove the applications.
  delete_propagation_policy = "RETAIN"

  configuration {
    argo_cd {
      namespace = "argocd"

      aws_idc {
        idc_instance_arn = var.identity_center.instance_arn
        idc_region       = var.identity_center.region
      }

      dynamic "network_access" {
        for_each = var.argocd_private_endpoint ? [1] : []
        content {
          vpce_ids = [aws_vpc_endpoint.argocd[0].id]
        }
      }

      dynamic "rbac_role_mapping" {
        for_each = var.argocd_rbac
        content {
          role = rbac_role_mapping.value.role

          dynamic "identity" {
            for_each = rbac_role_mapping.value.identities
            content {
              id   = identity.value.id
              type = identity.value.type
            }
          }
        }
      }
    }
  }

  depends_on = [aws_iam_role_policy.argocd]
}

# EKS creates the capability role's access entry itself, with no
# permissions. What Argo CD may do in the cluster, following the EKS
# guide's least-privilege setup: read everything (discovery, health, diff),
# write in the application namespaces only. No cluster-scoped writes: it
# cannot create namespaces, CRDs or RBAC; the gitops root creates
# namespaces, the platform team owns the rest.
resource "aws_eks_access_policy_association" "argocd_read" {
  cluster_name  = module.eks.name
  principal_arn = aws_iam_role.argocd.arn
  policy_arn    = "arn:${local.partition}:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_capability.argocd]
}

resource "aws_eks_access_policy_association" "argocd_deploy" {
  cluster_name  = module.eks.name
  principal_arn = aws_iam_role.argocd.arn
  policy_arn    = "arn:${local.partition}:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

  access_scope {
    type       = "namespace"
    namespaces = local.app_namespaces
  }

  depends_on = [aws_eks_capability.argocd]
}

# Private UI and API: the Argo CD hostname resolves to this endpoint's
# addresses, reachable from the VPC (and what is routed into it) only.
resource "aws_vpc_endpoint" "argocd" {
  count = var.argocd_private_endpoint ? 1 : 0

  vpc_id              = module.network.vpc_id
  service_name        = "com.amazonaws.${local.region}.eks-capabilities"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.network.private_subnet_ids
  security_group_ids  = [aws_security_group.argocd_endpoint[0].id]
  private_dns_enabled = true

  tags = { Name = "${local.name}-argocd" }
}

resource "aws_security_group" "argocd_endpoint" {
  count = var.argocd_private_endpoint ? 1 : 0

  name        = "${local.name}-argocd-endpoint"
  description = "Argo CD endpoint: HTTPS from inside the VPC."
  vpc_id      = module.network.vpc_id

  tags = { Name = "${local.name}-argocd-endpoint" }
}

resource "aws_vpc_security_group_ingress_rule" "argocd_endpoint" {
  count = var.argocd_private_endpoint ? 1 : 0

  security_group_id = aws_security_group.argocd_endpoint[0].id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "Argo CD UI and API from the VPC"
}

# The controllers run outside the cluster, so their logs are vended to
# CloudWatch rather than visible with kubectl: one group, a delivery per
# component, the platform key and the platform retention.
locals {
  argocd_log_types = {
    application    = "EKS_CAPABILITY_ARGOCD_APPLICATION_LOGS"
    applicationset = "EKS_CAPABILITY_ARGOCD_APPLICATIONSET_LOGS"
    commitserver   = "EKS_CAPABILITY_ARGOCD_COMMITSERVER_LOGS"
    reposerver     = "EKS_CAPABILITY_ARGOCD_REPOSERVER_LOGS"
    server         = "EKS_CAPABILITY_ARGOCD_SERVER_LOGS"
  }
}

resource "aws_cloudwatch_log_group" "argocd" {
  name              = "/aws/eks/${local.name}/capabilities/argocd"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.platform.arn
}

resource "aws_cloudwatch_log_delivery_source" "argocd" {
  for_each = local.argocd_log_types

  name         = "${local.name}-argocd-${each.key}"
  log_type     = each.value
  resource_arn = aws_eks_capability.argocd.arn
}

resource "aws_cloudwatch_log_delivery_destination" "argocd" {
  name = "${local.name}-argocd"

  delivery_destination_configuration {
    destination_resource_arn = aws_cloudwatch_log_group.argocd.arn
  }
}

resource "aws_cloudwatch_log_delivery" "argocd" {
  for_each = local.argocd_log_types

  delivery_source_name     = aws_cloudwatch_log_delivery_source.argocd[each.key].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.argocd.arn
}
