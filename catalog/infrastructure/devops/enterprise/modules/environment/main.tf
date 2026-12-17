# One environment of the platform, in its own account: a private network, a
# private EKS Auto Mode cluster, Argo CD as an EKS capability, and the
# in-VPC runner that is the only way CI reaches the cluster's API.

module "network" {
  source = "../network"

  name                     = local.name
  cidr_block               = var.vpc_cidr
  cluster_name             = local.name
  single_nat_gateway       = var.single_nat_gateway
  flow_log_retention_days  = var.log_retention_days
  kms_key_arn              = aws_kms_key.platform.arn
  permissions_boundary_arn = local.permissions_boundary_arn
}

module "eks" {
  source = "../eks"

  name                     = local.name
  kubernetes_version       = var.kubernetes_version
  deletion_protection      = var.deletion_protection
  subnet_ids               = module.network.private_subnet_ids
  log_retention_days       = var.log_retention_days
  kms_key_arn              = aws_kms_key.platform.arn
  permissions_boundary_arn = local.permissions_boundary_arn

  # Terraform's apply role creates the in-cluster objects of the gitops
  # root; break-glass roles are for incidents. Nobody else is admin.
  admin_principal_arns = concat([local.terraform_apply_role_arn], var.break_glass_role_arns)

  # Pull-request plans of the gitops root: the cluster without Secrets,
  # plus the Secrets of `argocd` (a cluster ARN, no credential).
  viewer_principal_arns    = [local.terraform_plan_role_arn]
  viewer_secret_namespaces = ["argocd"]

  # No deploy identity: CI never deploys. Argo CD does, with the access
  # policies of argocd.tf.
  deployers = {}

  api_client_security_group_ids = { runner = aws_security_group.runner.id }
}
