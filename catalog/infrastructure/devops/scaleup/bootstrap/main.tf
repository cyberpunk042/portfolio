# The identities GitHub Actions uses to run Terraform in this repository.
#
#   terraform-plan            pull requests     read-only, plus the lock files
#                             and main
#   terraform-apply-<scope>   environment:infra-<scope> only, so only a job
#                             that passed that environment's gates (branch
#                             `main`, reviewers for production) gets one
#
# All of them live under /terraform/, which the platform boundary puts out
# of reach of every role Terraform runs as: no role can rewrite its own trust
# or permissions. Changing them means changing this root, applied by an
# administrator (README §6.1).
locals {
  terraform_path = "/terraform/"
}

module "plan_role" {
  source = "../modules/github-oidc-role"

  name           = "terraform-plan"
  description    = "Terraform plan for pull requests of ${var.infra_repository.owner}/${var.infra_repository.name}."
  path           = local.terraform_path
  repository     = var.infra_repository
  subject_format = var.subject_format
  # Pull requests, and main: on main the plan is made here, read-only, and
  # the apply job applies that saved plan once the environment approves.
  subject_contexts         = ["pull_request", "ref:refs/heads/main"]
  oidc_provider_arn        = aws_iam_openid_connect_provider.github.arn
  permissions_boundary_arn = aws_iam_policy.boundary.arn

  managed_policy_arns = ["arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"]

  # Plans read every state (a root's plan may need another's outputs later)
  # and take the lock like any run, so a plan never reads a state that an
  # apply is halfway through writing. They cannot write a state file.
  policy_json = jsonencode({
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

module "apply_role" {
  source   = "../modules/github-oidc-role"
  for_each = local.scopes

  name                     = "terraform-apply-${each.key}"
  description              = "Terraform apply of the ${each.key} roots of ${var.infra_repository.owner}/${var.infra_repository.name}."
  path                     = local.terraform_path
  repository               = var.infra_repository
  subject_format           = var.subject_format
  subject_contexts         = ["environment:infra-${each.key}"]
  oidc_provider_arn        = aws_iam_openid_connect_provider.github.arn
  permissions_boundary_arn = aws_iam_policy.boundary.arn

  # Everything but IAM, Organizations and Account; IAM is granted below,
  # for /platform/ roles only.
  managed_policy_arns = ["arn:${local.partition}:iam::aws:policy/PowerUserAccess"]

  policy_json = local.apply_role_policies[each.key]
}

locals {
  # Kept as locals so the tests can assert the documents AWS receives.
  apply_role_policies = { for scope in local.scopes : scope => jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListOwnState"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
        Condition = {
          StringLike = { "s3:prefix" = ["${scope}/*"] }
        }
      },
      {
        # Explicit, so that narrowing PowerUserAccess later keeps state
        # working. The bucket policy (state.tf) denies other prefixes.
        Sid      = "OwnState"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = "${local.state_bucket_arn}/${scope}/*"
      },
      {
        Sid      = "OwnLock"
        Effect   = "Allow"
        Action   = "s3:DeleteObject"
        Resource = "${local.state_bucket_arn}/${scope}/*.tflock"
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
      {
        Sid      = "PassPlatformRoles"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = local.platform_role_arns
        Condition = {
          StringEquals = {
            "iam:PassedToService" = ["eks.amazonaws.com", "ec2.amazonaws.com", "vpc-flow-logs.amazonaws.com"]
          }
        }
      },
      {
        # One account, three scopes: a scope's role cannot touch, nor tag
        # into, another scope's resources. Resources carry their scope in
        # the `environment` tag (provider default_tags of each root). This
        # is containment, not isolation; separate accounts are the
        # Enterprise answer.
        Sid      = "OtherScopes"
        Effect   = "Deny"
        Action   = "*"
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:ResourceTag/environment" = sort(setsubtract(local.scopes, [scope]))
          }
        }
      },
      {
        Sid      = "OtherScopesTags"
        Effect   = "Deny"
        Action   = "*"
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:RequestTag/environment" = sort(setsubtract(local.scopes, [scope]))
          }
        }
      },
    ]
    })
  }
}
