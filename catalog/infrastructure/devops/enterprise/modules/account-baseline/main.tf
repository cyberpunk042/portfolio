# What every account of the platform holds before Terraform can run in it:
# its state bucket's settings and key, the platform permissions boundary,
# and the two roles CI uses there.
#
#   terraform/terraform-plan    assumable by hub-plan only (pull requests,
#                               main, drift detection): read-only
#   terraform/terraform-apply   assumable by hub-apply-<scope> only, which
#                               only a job of environment infra-<scope> gets
#
# Neither trusts GitHub: GitHub's OIDC token is accepted in the
# shared-services account alone (bootstrap/hub.tf), so the list of who may
# reach production is one trust policy, in one account. Both roles live under
# /terraform/, out of the boundary's reach: no role Terraform runs as can
# rewrite its own trust or permissions.
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  state_bucket_arn = "arn:${local.partition}:s3:::${var.state_bucket}"

  # Roles created by the apply role live under /platform/ and carry the
  # boundary. Names in this module are a contract: the roots rebuild these
  # ARNs from the account ID.
  platform_role_arns = "arn:${local.partition}:iam::${local.account_id}:role/platform/*"
}

resource "aws_iam_role" "plan" {
  name                 = "terraform-plan"
  path                 = "/terraform/"
  description          = "Terraform plan in the ${var.scope} account; assumed through the hub only."
  assume_role_policy   = local.trust_policies.plan
  permissions_boundary = aws_iam_policy.boundary.arn
  max_session_duration = 3600
}

resource "aws_iam_role" "apply" {
  name                 = "terraform-apply"
  path                 = "/terraform/"
  description          = "Terraform apply in the ${var.scope} account; assumed through the hub only, by a job of infra-${var.scope}."
  assume_role_policy   = local.trust_policies.apply
  permissions_boundary = aws_iam_policy.boundary.arn
  max_session_duration = 3600
}

locals {
  # Kept as locals so the tests can assert the documents AWS receives.
  trust_policies = {
    for role, hub in { plan = var.hub_plan_role_arn, apply = var.hub_apply_role_arn } : role => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid       = "HubOnly"
        Effect    = "Allow"
        Principal = { AWS = hub }
        # TagSession: configure-aws-credentials tags the chained session
        # with the repository, workflow, actor and commit, which CloudTrail
        # then records with every call.
        Action = ["sts:AssumeRole", "sts:TagSession"]
      }]
    })
  }
}

resource "aws_iam_role_policy_attachment" "plan" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

# Plans take the lock like any run, so a plan never reads a state an apply
# is halfway through writing; they cannot write a state file.
resource "aws_iam_role_policy" "plan" {
  name = "terraform-plan-state"
  role = aws_iam_role.plan.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListState"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
      },
      {
        Sid      = "ReadState"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${local.state_bucket_arn}/*"
      },
      {
        Sid      = "Lock"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = "${local.state_bucket_arn}/*.tflock"
      },
      {
        Sid      = "StateKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
        Resource = aws_kms_key.state.arn
      },
    ]
  })
}

# Everything but IAM, Organizations and Account; IAM is granted below, for
# /platform/ roles only.
resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.apply.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/PowerUserAccess"
}

resource "aws_iam_role_policy" "apply" {
  name   = "terraform-apply-platform"
  role   = aws_iam_role.apply.id
  policy = local.apply_policy
}

locals {
  apply_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "ListState"
          Effect   = "Allow"
          Action   = "s3:ListBucket"
          Resource = local.state_bucket_arn
        },
        {
          # Explicit, so that narrowing PowerUserAccess later keeps state
          # working. One account, one scope: the whole bucket is its own.
          Sid      = "State"
          Effect   = "Allow"
          Action   = ["s3:GetObject", "s3:PutObject"]
          Resource = "${local.state_bucket_arn}/*"
        },
        {
          Sid      = "Lock"
          Effect   = "Allow"
          Action   = "s3:DeleteObject"
          Resource = "${local.state_bucket_arn}/*.tflock"
        },
        {
          Sid      = "StateKey"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
          Resource = aws_kms_key.state.arn
        },
        {
          # The boundary refuses any role created without it.
          Sid    = "PlatformRoles"
          Effect = "Allow"
          Action = [
            "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:UpdateRole",
            "iam:UpdateRoleDescription", "iam:UpdateAssumeRolePolicy",
            "iam:TagRole", "iam:UntagRole", "iam:PutRolePermissionsBoundary",
            "iam:PutRolePolicy", "iam:GetRolePolicy", "iam:DeleteRolePolicy",
            "iam:ListRolePolicies", "iam:AttachRolePolicy", "iam:DetachRolePolicy",
            "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
          ]
          Resource = local.platform_role_arns
        },
      ],
      length(var.pass_role_services) == 0 ? [] : [{
        Sid      = "PassPlatformRoles"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = local.platform_role_arns
        Condition = {
          StringEquals = { "iam:PassedToService" = var.pass_role_services }
        }
      }],
      length(var.pass_role_unconditioned) == 0 ? [] : [{
        Sid      = "PassNamedPlatformRoles"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = [for n in var.pass_role_unconditioned : "arn:${local.partition}:iam::${local.account_id}:role/platform/${n}"]
      }],
    )
  })
}
