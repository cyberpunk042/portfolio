data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

# Created by bootstrap/ under fixed names (bootstrap/locals.tf).
locals {
  iam_prefix               = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
  oidc_provider_arn        = "${local.iam_prefix}:oidc-provider/token.actions.githubusercontent.com"
  permissions_boundary_arn = "${local.iam_prefix}:policy/platform-boundary"
}
