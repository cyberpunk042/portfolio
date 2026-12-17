data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  # One Terraform root (or group of roots) per entry; each has its own apply
  # role, state prefix and GitHub environment.
  #   global       ECR, build role, application repository settings
  #   staging      VPC, EKS, deploy role, namespace (platform + cluster)
  #   production   the same, behind required reviewers
  scopes = toset(["global", "staging", "production"])

  state_bucket_arn = "arn:${local.partition}:s3:::${var.state_bucket}"

  # Roles created by the apply roles live under this path and must carry the
  # platform boundary; the Terraform roles themselves live under /terraform/.
  # The other roots rebuild these ARNs from the account ID: the names in
  # boundary.tf and roles.tf are a contract.
  platform_role_arns = "arn:${local.partition}:iam::${local.account_id}:role/platform/*"
}
