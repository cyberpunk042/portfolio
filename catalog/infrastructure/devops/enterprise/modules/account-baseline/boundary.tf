# The platform permissions boundary of this account: the ceiling for every
# role Terraform creates (path /platform/) and for the Terraform roles
# themselves. A boundary grants nothing; it caps what identity policies can
# grant. Hence the broad Allow, followed by the denies that matter:
#
#   1. no role without this boundary, and no removing it;
#   2. no IAM writes outside /platform/ (and the paths AWS services own):
#      the Terraform and hub roles, the OIDC provider, this policy and
#      human access are out of reach, and no IAM user or access key can be
#      created;
#   3. no weakening of the state bucket or its key;
#   4. no deleting or re-pointing the GitHub connection an administrator
#      approved.
#
# Together: an apply role can build the roles a cluster needs, but cannot
# create a role more powerful than itself or rewrite its own trust.
locals {
  boundary_name = "platform-boundary"
  boundary_arn  = "arn:${local.partition}:iam::${local.account_id}:policy/${local.boundary_name}"
}

# A boundary must allow everything its roles may ever need; the denies
# below are what it is for.
#trivy:ignore:AWS-0057
resource "aws_iam_policy" "boundary" {
  #checkov:skip=CKV_AWS_62:Permissions boundary: the Allow is a ceiling and grants nothing; the denies are the control.
  #checkov:skip=CKV_AWS_63:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV_AWS_286:Permissions boundary: see CKV_AWS_62. Escalation paths are what the denies close.
  #checkov:skip=CKV_AWS_287:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV_AWS_288:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV_AWS_289:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV_AWS_290:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV_AWS_355:Permissions boundary: see CKV_AWS_62.
  #checkov:skip=CKV2_AWS_40:Permissions boundary: see CKV_AWS_62. IAM writes are denied outside /platform/.
  name        = local.boundary_name
  description = "Ceiling for roles created by Terraform and for the Terraform roles."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "Ceiling"
        Effect   = "Allow"
        Action   = "*"
        Resource = "*"
      },
      {
        Sid      = "NoRoleWithoutBoundary"
        Effect   = "Deny"
        Action   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
        Resource = "*"
        Condition = {
          StringNotEquals = { "iam:PermissionsBoundary" = local.boundary_arn }
        }
      },
      {
        Sid      = "NoBoundaryRemoval"
        Effect   = "Deny"
        Action   = "iam:DeleteRolePermissionsBoundary"
        Resource = "*"
      },
      {
        Sid    = "NoIamWritesOutsidePlatformPath"
        Effect = "Deny"
        # Every IAM write verb; reads and iam:PassRole are not listed.
        Action = [
          "iam:Add*", "iam:Attach*", "iam:Change*", "iam:Create*",
          "iam:Deactivate*", "iam:Delete*", "iam:Detach*", "iam:Enable*",
          "iam:Put*", "iam:Remove*", "iam:Reset*", "iam:Resync*",
          "iam:Set*", "iam:Tag*", "iam:Untag*", "iam:Update*", "iam:Upload*",
        ]
        NotResource = [
          local.platform_role_arns,
          # Services (EKS, ELB, Auto Scaling) create their own roles here;
          # AWS itself refuses changes to them.
          "arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/*",
          # EKS Auto Mode adds the node role to instance profiles named
          # eks*, with the cluster role's permissions (AmazonEKSComputePolicy:
          # iam:AddRoleToInstanceProfile on instance-profile/eks*).
          "arn:${local.partition}:iam::${local.account_id}:instance-profile/eks*",
        ]
      },
      {
        Sid    = "NoStateTampering"
        Effect = "Deny"
        Action = [
          "s3:DeleteBucket",
          "s3:DeleteBucketPolicy",
          "s3:PutBucketPolicy",
          "s3:PutBucketVersioning",
          "s3:PutEncryptionConfiguration",
          "s3:PutLifecycleConfiguration",
          "s3:PutBucketPublicAccessBlock",
          "s3:PutBucketOwnershipControls",
          "s3:DeleteObjectVersion",
        ]
        Resource = [local.state_bucket_arn, "${local.state_bucket_arn}/*"]
      },
      {
        Sid      = "NoStateKeyTampering"
        Effect   = "Deny"
        Action   = ["kms:ScheduleKeyDeletion", "kms:DisableKey", "kms:PutKeyPolicy", "kms:DeleteAlias", "kms:UpdateAlias"]
        Resource = [aws_kms_key.state.arn]
      },
      {
        Sid      = "NoConnectionTampering"
        Effect   = "Deny"
        Action   = ["codeconnections:DeleteConnection", "codeconnections:UpdateConnectionInstallation", "codestar-connections:DeleteConnection", "codestar-connections:UpdateConnectionInstallation"]
        Resource = "*"
      },
    ]
  })
}
