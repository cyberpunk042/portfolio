data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  iam_prefix = "arn:${local.partition}:iam::${local.account_id}"

  # Created by bootstrap/ under fixed names (bootstrap/locals.tf).
  oidc_provider_arn        = "${local.iam_prefix}:oidc-provider/token.actions.githubusercontent.com"
  permissions_boundary_arn = "${local.iam_prefix}:policy/platform-boundary"
  terraform_apply_role_arn = "${local.iam_prefix}:role/terraform/terraform-apply-${var.name}"
  terraform_plan_role_arn  = "${local.iam_prefix}:role/terraform/terraform-plan"

  # Built from the name rather than read from the cluster, so the deploy
  # role and the cluster's access entries do not depend on each other.
  cluster_arn = "arn:${local.partition}:eks:${local.region}:${local.account_id}:cluster/${var.name}"
}
