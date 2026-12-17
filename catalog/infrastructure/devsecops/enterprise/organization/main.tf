# The organisation's guardrails, attached to the root (or, while they are
# rolled out, to the OUs in policy_targets): they bind every member account
# below, whatever its own administrators do. (The management
# account is never bound by SCPs or RCPs; nothing runs there but the
# organisation itself and bootstrap.)
#
#   SCP  protect-security-baseline  nobody but the baseline's own roles may
#                                   stop, change or hide the security
#                                   services, the audit logs or the roles
#                                   that run them
#   SCP  guardrails                 no leaving the organisation, no IAM users
#                                   or access keys, IMDSv2 only, encrypted
#                                   volumes only
#   SCP  region-restriction         one region, plus global services
#   RCP  data-perimeter             the organisation's data is reachable by
#                                   the organisation's identities, and by AWS
#                                   services acting for it, over TLS
#   EC2 declarative  ec2-baseline   no public AMIs, no public EBS snapshots
#
# Each document is a local so the tests assert what AWS receives, including
# its size: an SCP or an RCP holds at most 5,120 characters.

data "aws_organizations_organization" "this" {}

locals {
  partition = data.aws_partition.current.partition
  root_id   = data.aws_organizations_organization.this.roots[0].id
  targets   = length(var.policy_targets) > 0 ? var.policy_targets : [local.root_id]

  iam = "arn:${local.partition}:iam::*"

  # Principals the baseline protection does not apply to: the Terraform
  # roles of this stack (bootstrap/roles.tf; the SCP itself keeps anyone
  # else from creating a role under /terraform/), the roles StackSets
  # runs as in each member account to deploy the Config recorder, and the
  # administrators' break-glass role.
  baseline_principals = [
    "${local.iam}:role/terraform/*",
    "${local.iam}:role/stacksets-exec-*",
    "${local.iam}:role/${var.admin_role_name}",
  ]

  not_baseline = { ArnNotLike = { "aws:PrincipalArn" = local.baseline_principals } }
  not_admin    = { ArnNotLike = { "aws:PrincipalArn" = ["${local.iam}:role/${var.admin_role_name}"] } }

  log_buckets = [
    "arn:${local.partition}:s3:::${local.names.archive_bucket}",
    "arn:${local.partition}:s3:::${local.names.config_bucket}",
  ]

  protect_security_baseline = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ProtectSecurityServices"
        Effect = "Deny"
        Action = [
          "cloudtrail:DeleteTrail", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail", "cloudtrail:PutEventSelectors",
          "config:DeleteConfigurationRecorder", "config:DeleteDeliveryChannel", "config:DeleteRetentionConfiguration",
          "config:PutConfigurationRecorder", "config:PutDeliveryChannel", "config:StopConfigurationRecorder",
          "guardduty:DeleteDetector", "guardduty:DeleteMembers", "guardduty:DisassociateFromAdministratorAccount",
          "guardduty:DisassociateFromMasterAccount", "guardduty:DisassociateMembers", "guardduty:StopMonitoringMembers",
          "guardduty:UpdateDetector",
          "securityhub:BatchDisableStandards", "securityhub:DeleteMembers", "securityhub:DisableSecurityHub",
          "securityhub:DisassociateFromAdministratorAccount", "securityhub:DisassociateFromMasterAccount",
          "securityhub:DisassociateMembers", "securityhub:UpdateStandardsControl",
          "access-analyzer:CreateArchiveRule", "access-analyzer:DeleteAnalyzer", "access-analyzer:UpdateArchiveRule",
          "inspector2:Disable", "inspector2:DisableDelegatedAdminAccount", "inspector2:DisassociateMember",
        ]
        Resource  = "*"
        Condition = local.not_baseline
      },
      {
        # The roles that run the baseline, and GitHub's OIDC provider.
        Sid    = "ProtectBaselineIdentities"
        Effect = "Deny"
        Action = [
          "iam:AttachRolePolicy", "iam:CreateRole", "iam:DeleteRole", "iam:DeleteRolePermissionsBoundary",
          "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy",
          "iam:TagRole", "iam:UntagRole", "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:UpdateRoleDescription",
          "iam:AddClientIDToOpenIDConnectProvider", "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
          "iam:RemoveClientIDFromOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint",
        ]
        Resource = [
          "${local.iam}:role/terraform/*",
          "${local.iam}:role/${local.names.config_recorder_role}",
          "${local.iam}:role/${local.names.config_aggregator_role}",
          "${local.iam}:oidc-provider/token.actions.githubusercontent.com",
        ]
        Condition = local.not_baseline
      },
      {
        Sid    = "ProtectLogArchiveBuckets"
        Effect = "Deny"
        Action = [
          "s3:DeleteBucket", "s3:DeleteBucketPolicy", "s3:PutBucketPolicy", "s3:PutBucketVersioning",
          "s3:PutLifecycleConfiguration", "s3:PutBucketObjectLockConfiguration", "s3:PutEncryptionConfiguration",
        ]
        Resource  = local.log_buckets
        Condition = local.not_baseline
      },
      {
        Sid    = "ProtectLogArchiveKey"
        Effect = "Deny"
        Action = [
          "kms:DisableKey", "kms:PutKeyPolicy", "kms:ScheduleKeyDeletion",
          "kms:DeleteAlias", "kms:UpdateAlias", "kms:CreateGrant",
        ]
        Resource = "*"
        Condition = merge(local.not_baseline, {
          "ForAnyValue:StringEquals" = { "kms:ResourceAliases" = local.names.log_key_alias }
        })
      },
    ]
  })

  guardrails = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "StayInTheOrganization"
        Effect   = "Deny"
        Action   = "organizations:LeaveOrganization"
        Resource = "*"
      },
      {
        # People sign in through the identity provider; workloads use roles.
        # A long-lived access key is the credential most often leaked.
        Sid       = "NoLongLivedCredentials"
        Effect    = "Deny"
        Action    = ["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile"]
        Resource  = "*"
        Condition = local.not_admin
      },
      {
        # Instance credentials only through a session token (IMDSv2): the
        # SSRF path to them is closed.
        Sid       = "RequireImdsV2"
        Effect    = "Deny"
        Action    = "ec2:RunInstances"
        Resource  = "arn:${local.partition}:ec2:*:*:instance/*"
        Condition = { StringNotEquals = { "ec2:MetadataHttpTokens" = "required" } }
      },
      {
        # Whatever an account's EBS default says: no unencrypted volume is
        # created or launched.
        Sid       = "RequireEncryptedVolumes"
        Effect    = "Deny"
        Action    = ["ec2:CreateVolume", "ec2:RunInstances"]
        Resource  = "arn:${local.partition}:ec2:*:*:volume/*"
        Condition = { Bool = { "ec2:Encrypted" = "false" } }
      },
      {
        Sid       = "KeepS3AccountPublicAccessBlock"
        Effect    = "Deny"
        Action    = ["s3:PutAccountPublicAccessBlock", "s3:DeleteAccountPublicAccessBlock"]
        Resource  = "*"
        Condition = local.not_admin
      },
    ]
  })

  region_restriction = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "OneRegionPlusGlobalServices"
      Effect    = "Deny"
      NotAction = var.global_service_actions
      Resource  = "*"
      Condition = merge(local.not_admin, {
        StringNotEquals = { "aws:RequestedRegion" = [var.region] }
      })
    }]
  })

  # The services RCPs apply to, from AWS's data perimeter policy examples
  # (aws-samples/data-perimeter-policy-examples, identity_perimeter_rcp).
  # An RCP naming an unsupported service is rejected, so this list is not
  # a wish list.
  rcp_services = [
    "s3", "kms", "sqs", "secretsmanager", "cognito-idp", "logs", "dynamodb", "ecr", "aoss",
    "codeartifact", "dsql", "events", "elasticfilesystem", "schemas", "signer", "sns",
    "ssm-incidents", "cloudtrail-data", "acm-pca",
  ]
  rcp_actions = [for s in local.rcp_services : "${s}:*"]

  # A resource tagged dp:exclude:identity=true is deliberately shared
  # outside the organisation (a public dataset, a partner's bucket); the
  # tag itself is a reviewed change in the owning account.
  outside_org = merge(
    { "aws:PrincipalOrgID" = var.organization_id, "aws:ResourceTag/dp:exclude:identity" = "true" },
    length(var.trusted_external_accounts) > 0 ? { "aws:PrincipalAccount" = var.trusted_external_accounts } : {},
  )
  not_for_org = merge(
    { "aws:SourceOrgID" = var.organization_id, "aws:ResourceTag/dp:exclude:identity" = "true" },
    length(var.trusted_external_accounts) > 0 ? { "aws:SourceAccount" = var.trusted_external_accounts } : {},
  )

  data_perimeter = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Only identities of the organisation (or AWS services) reach its
        # data: a stolen key from another account, or a bucket policy
        # mistakenly opened to "*", gets nothing.
        Sid       = "EnforceOrgIdentities"
        Effect    = "Deny"
        Principal = "*"
        Action    = concat(local.rcp_actions, ["sts:AssumeRole"])
        Resource  = "*"
        Condition = {
          StringNotEqualsIfExists = local.outside_org
          BoolIfExists            = { "aws:PrincipalIsAWSService" = "false" }
        }
      },
      {
        # An AWS service acting for another organisation (the confused
        # deputy) cannot use the organisation's resources.
        Sid       = "EnforceConfusedDeputyProtection"
        Effect    = "Deny"
        Principal = "*"
        Action    = concat(local.rcp_actions, ["sts:*"])
        Resource  = "*"
        Condition = {
          StringNotEqualsIfExists = local.not_for_org
          Null                    = { "aws:SourceAccount" = "false" }
          Bool                    = { "aws:PrincipalIsAWSService" = "true" }
        }
      },
      {
        Sid       = "EnforceSecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["s3:*", "sqs:*", "kms:*", "secretsmanager:*", "sts:*"]
        Resource  = "*"
        Condition = { BoolIfExists = { "aws:SecureTransport" = "false" } }
      },
    ]
  })

  # The attribute names come from the AWS provider's acceptance tests
  # (image_block_public_access) and AWS Control Tower's CT.EC2.PV.7
  # (snapshot_block_public_access).
  ec2_baseline = jsonencode({
    ec2_attributes = {
      exception_message = {
        "@@assign" = "Blocked by the organisation's EC2 baseline (devsecops-enterprise/organization). Ask the security team."
      }
      image_block_public_access = {
        state = { "@@assign" = "block_new_sharing" }
      }
      snapshot_block_public_access = {
        state = { "@@assign" = "block_all_sharing" }
      }
    }
  })

  policies = {
    "protect-security-baseline" = { type = "SERVICE_CONTROL_POLICY", content = local.protect_security_baseline, description = "Nobody but the baseline's own roles may stop, change or hide the security services, the audit logs or the roles that run them." }
    "guardrails"                = { type = "SERVICE_CONTROL_POLICY", content = local.guardrails, description = "No leaving the organisation, no IAM users or access keys, IMDSv2 only, encrypted volumes only, S3 account public access block kept." }
    "region-restriction"        = { type = "SERVICE_CONTROL_POLICY", content = local.region_restriction, description = "Only ${var.region}, plus global services." }
    "data-perimeter"            = { type = "RESOURCE_CONTROL_POLICY", content = local.data_perimeter, description = "The organisation's data is reachable by its own identities, and by AWS services acting for it, over TLS only." }
    "ec2-baseline"              = { type = "DECLARATIVE_POLICY_EC2", content = local.ec2_baseline, description = "No public AMIs, no public EBS snapshots." }
  }
}

resource "aws_organizations_policy" "this" {
  for_each = local.policies

  name        = each.key
  type        = each.value.type
  description = each.value.description
  content     = each.value.content
}

resource "aws_organizations_policy_attachment" "this" {
  for_each = {
    for pair in setproduct(keys(local.policies), local.targets) : "${pair[0]}/${pair[1]}" => { policy = pair[0], target = pair[1] }
  }

  policy_id = aws_organizations_policy.this[each.value.policy].id
  target_id = each.value.target
}
