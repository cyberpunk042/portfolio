data "aws_partition" "current" {}

locals {
  partition = data.aws_partition.current.partition

  # Created by bootstrap/ under fixed names.
  iam_prefix               = "arn:${local.partition}:iam::${var.accounts.shared}"
  oidc_provider_arn        = "${local.iam_prefix}:oidc-provider/token.actions.githubusercontent.com"
  permissions_boundary_arn = "${local.iam_prefix}:policy/platform-boundary"

  services = toset(yamldecode(file("${path.root}/../../services.yaml")).services)
}
