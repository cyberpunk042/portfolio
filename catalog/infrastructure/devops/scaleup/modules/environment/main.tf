# One environment of the application: network, cluster, and the identity
# and GitHub environment the pipeline deploys through.

module "network" {
  source = "../network"

  name                     = var.name
  cidr_block               = var.vpc_cidr
  cluster_name             = var.name
  single_nat_gateway       = var.single_nat_gateway
  kms_key_arn              = aws_kms_key.platform.arn
  permissions_boundary_arn = local.permissions_boundary_arn
}

module "eks" {
  source = "../eks"

  name                     = var.name
  kubernetes_version       = var.kubernetes_version
  deletion_protection      = var.deletion_protection
  subnet_ids               = module.network.private_subnet_ids
  public_access_cidrs      = var.public_access_cidrs
  kms_key_arn              = aws_kms_key.platform.arn
  permissions_boundary_arn = local.permissions_boundary_arn

  # This environment's apply role administers the cluster (the cluster
  # root creates the namespace with it); pull-request plans read it.
  admin_principal_arns  = [local.terraform_apply_role_arn]
  viewer_principal_arns = [local.terraform_plan_role_arn]
  deployers = {
    app = {
      principal_arn = module.deploy_role.arn
      namespaces    = [var.namespace]
    }
  }
}

# The deploy identity: only a job running in this GitHub environment, which
# itself only accepts main (and reviewers, when set), can assume it.
module "deploy_role" {
  source = "../github-oidc-role"

  name                     = "deploy-${var.name}"
  description              = "Helm deploys of ${var.app_repository.owner}/${var.app_repository.name} to ${var.name}."
  repository               = var.app_repository
  subject_format           = var.subject_format
  subject_contexts         = ["environment:${var.name}"]
  oidc_provider_arn        = local.oidc_provider_arn
  permissions_boundary_arn = local.permissions_boundary_arn

  # Enough for `aws eks update-kubeconfig`; what it may do inside the
  # cluster is the access entry above (Edit, one namespace).
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "DescribeCluster"
      Effect   = "Allow"
      Action   = "eks:DescribeCluster"
      Resource = local.cluster_arn
    }]
  })
}
