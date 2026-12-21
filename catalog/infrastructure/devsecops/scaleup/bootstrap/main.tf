# The identities GitHub Actions uses to run Terraform in this repository.
#
#   terraform-plan            pull_request and main   ReadOnlyAccess, read
#                                                     every state, take locks
#   terraform-apply-account   environment:infra-account
#                                                     the account baseline's
#                                                     services and names only
#   terraform-apply-github    environment:infra-github
#                                                     its own state, nothing
#                                                     else in AWS
#
# On main the plan is made by terraform-plan and the apply job applies that
# saved plan once the environment's reviewers approve it.
#
# No role can create or change an IAM user, role or policy. The only IAM
# writes are creating the service-linked roles of the baseline's services and
# tagging and passing AWS Config's. So a merged change cannot give anything
# more access than this file does, and this file is applied by an
# administrator.

# GitHub's OIDC issuer, trusted for the STS audience only. AWS validates the
# issuer's certificate itself, so no thumbprint is pinned.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  arn_prefix = {
    cloudtrail = "arn:${local.partition}:cloudtrail:${var.region}:${local.account_id}"
    kms        = "arn:${local.partition}:kms:${var.region}:${local.account_id}"
    sns        = "arn:${local.partition}:sns:${var.region}:${local.account_id}"
    events     = "arn:${local.partition}:events:${var.region}:${local.account_id}"
    analyzer   = "arn:${local.partition}:access-analyzer:${var.region}:${local.account_id}"
  }
  archive_bucket_arn = "arn:${local.partition}:s3:::${local.account.archive_bucket}"
  config_bucket_arn  = "arn:${local.partition}:s3:::${local.account.config_bucket}"
  access_logs_arn    = "arn:${local.partition}:s3:::${local.account.access_logs}"
  config_role_arn    = "arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig"

  # Exact subjects per role: a new branch or environment never inherits
  # access by accident.
  role_subjects = {
    plan    = ["pull_request", "ref:refs/heads/main"]
    account = ["environment:infra-account"]
    github  = ["environment:infra-github"]
  }

  # Kept as locals so the tests assert the documents AWS receives.
  trust_policies = {
    for role, contexts in local.role_subjects : role => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid       = "GitHubActionsOIDC"
        Effect    = "Allow"
        Action    = "sts:AssumeRoleWithWebIdentity"
        Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = [for context in contexts : "${local.subject_prefix}:${context}"]
          }
        }
      }]
    })
  }

  state_key_use = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]

  plan_statements = [
    { Sid = "ListState", Effect = "Allow", Action = "s3:ListBucket", Resource = local.state_bucket_arn },
    { Sid = "ReadState", Effect = "Allow", Action = "s3:GetObject", Resource = "${local.state_bucket_arn}/*" },
    # A plan takes the lock like any run, so it never reads a state that an
    # apply is halfway through writing; it cannot write a state file.
    { Sid = "Lock", Effect = "Allow", Action = ["s3:PutObject", "s3:DeleteObject"], Resource = "${local.state_bucket_arn}/*.tflock" },
    { Sid = "StateKey", Effect = "Allow", Action = local.state_key_use, Resource = aws_kms_key.state.arn },
  ]

  # Each apply role: its own state prefix, nothing else of the bucket. The
  # bucket policy (state.tf) denies the other prefixes as well.
  state_statements = {
    for scope in local.scopes : scope => [
      {
        Sid       = "ListOwnState"
        Effect    = "Allow"
        Action    = "s3:ListBucket"
        Resource  = local.state_bucket_arn
        Condition = { StringLike = { "s3:prefix" = ["${scope}/*"] } }
      },
      { Sid = "OwnState", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = "${local.state_bucket_arn}/${scope}/*" },
      { Sid = "OwnLock", Effect = "Allow", Action = "s3:DeleteObject", Resource = "${local.state_bucket_arn}/${scope}/*.tflock" },
      { Sid = "StateKey", Effect = "Allow", Action = local.state_key_use, Resource = aws_kms_key.state.arn },
    ]
  }

  # What ../account creates, and nothing else. Reads come from
  # ReadOnlyAccess; these are the writes, by service, scoped to the names in
  # locals.tf wherever the service supports resource-level permissions.
  account_statements = [
    {
      Sid      = "Trail"
      Effect   = "Allow"
      Action   = "cloudtrail:*"
      Resource = "${local.arn_prefix.cloudtrail}:trail/${local.account.trail}"
    },
    {
      Sid      = "LogBuckets"
      Effect   = "Allow"
      Action   = "s3:*"
      Resource = [local.archive_bucket_arn, "${local.archive_bucket_arn}/*", local.config_bucket_arn, "${local.config_bucket_arn}/*", local.access_logs_arn, "${local.access_logs_arn}/*"]
    },
    {
      # The point of the archive: nothing Terraform runs as may shorten a
      # lock, delete a log or remove a bucket. Explicit, so that it also
      # overrides anything a bucket policy might grant.
      Sid    = "ProtectAuditLogs"
      Effect = "Deny"
      Action = [
        "s3:BypassGovernanceRetention", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:DeleteBucket",
      ]
      Resource = [local.archive_bucket_arn, "${local.archive_bucket_arn}/*", local.config_bucket_arn, "${local.config_bucket_arn}/*", local.access_logs_arn, "${local.access_logs_arn}/*"]
    },
    {
      Sid      = "AccountPublicAccessBlock"
      Effect   = "Allow"
      Action   = ["s3:PutAccountPublicAccessBlock", "s3:GetAccountPublicAccessBlock"]
      Resource = "*"
    },
    {
      # CreateKey has no resource to scope to. Keys are then managed by ARN;
      # the state key is excluded below.
      Sid      = "CreateKey"
      Effect   = "Allow"
      Action   = ["kms:CreateKey", "kms:TagResource"]
      Resource = "*"
    },
    {
      Sid      = "ManageKeys"
      Effect   = "Allow"
      Action   = "kms:*"
      Resource = "${local.arn_prefix.kms}:key/*"
    },
    {
      Sid      = "BaselineAlias"
      Effect   = "Allow"
      Action   = ["kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"]
      Resource = "${local.arn_prefix.kms}:${local.account.key_alias}"
    },
    {
      # Only usage of the state key, never its administration: without this,
      # ManageKeys would let a merged change schedule its deletion.
      Sid       = "NotTheStateKey"
      Effect    = "Deny"
      NotAction = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:DescribeKey"]
      Resource  = aws_kms_key.state.arn
    },
    {
      # These services have no resource-level permissions for most of
      # their configuration actions.
      Sid      = "SecurityServices"
      Effect   = "Allow"
      Action   = ["guardduty:*", "securityhub:*", "inspector2:*", "config:*"]
      Resource = "*"
    },
    {
      Sid      = "Analyzers"
      Effect   = "Allow"
      Action   = "access-analyzer:*"
      Resource = ["${local.arn_prefix.analyzer}:analyzer/${local.account.analyzer}", "${local.arn_prefix.analyzer}:analyzer/${local.account.unused_analyzer}"]
    },
    {
      Sid      = "FindingsRules"
      Effect   = "Allow"
      Action   = "events:*"
      Resource = ["${local.arn_prefix.events}:rule/${local.account.findings_rule}", "${local.arn_prefix.events}:rule/${local.account.root_rule}"]
    },
    {
      Sid      = "AlertsTopic"
      Effect   = "Allow"
      Action   = "sns:*"
      Resource = "${local.arn_prefix.sns}:${local.account.alerts_topic}"
    },
    {
      Sid      = "Budget"
      Effect   = "Allow"
      Action   = "budgets:*"
      Resource = "arn:${local.partition}:budgets::${local.account_id}:budget/${local.account.budget}"
    },
    {
      Sid    = "AccountDefaults"
      Effect = "Allow"
      Action = [
        "ec2:EnableEbsEncryptionByDefault", "ec2:DisableEbsEncryptionByDefault",
        "ec2:ModifyInstanceMetadataDefaults",
        "ec2:EnableSnapshotBlockPublicAccess", "ec2:DisableSnapshotBlockPublicAccess",
        "ec2:EnableImageBlockPublicAccess", "ec2:DisableImageBlockPublicAccess",
      ]
      Resource = "*"
    },
    {
      Sid      = "SecurityContact"
      Effect   = "Allow"
      Action   = ["account:PutAlternateContact", "account:DeleteAlternateContact"]
      Resource = "arn:${local.partition}:account::${local.account_id}:account"
    },
    {
      # The roles AWS services create for themselves, for these services
      # only. Their permissions are AWS's, not this repository's.
      Sid      = "ServiceLinkedRoles"
      Effect   = "Allow"
      Action   = "iam:CreateServiceLinkedRole"
      Resource = "*"
      Condition = {
        StringEquals = {
          "iam:AWSServiceName" = [
            "access-analyzer.amazonaws.com",
            "agentless.inspector2.amazonaws.com",
            "config.amazonaws.com",
            "guardduty.amazonaws.com",
            "inspector2.amazonaws.com",
            "malware-protection.guardduty.amazonaws.com",
            "securityhub.amazonaws.com",
          ]
        }
      }
    },
    {
      # AWS Config's service-linked role is a Terraform resource (Config does
      # not create it): it carries the default tags and is handed to the
      # recorder.
      Sid      = "ConfigRoleTags"
      Effect   = "Allow"
      Action   = ["iam:TagRole", "iam:UntagRole"]
      Resource = local.config_role_arn
    },
    {
      Sid       = "PassConfigRole"
      Effect    = "Allow"
      Action    = "iam:PassRole"
      Resource  = local.config_role_arn
      Condition = { StringEquals = { "iam:PassedToService" = "config.amazonaws.com" } }
    },
  ]

  role_policies = {
    plan    = jsonencode({ Version = "2012-10-17", Statement = local.plan_statements })
    account = jsonencode({ Version = "2012-10-17", Statement = concat(local.state_statements.account, local.account_statements) })
    # The GitHub root's provider is GitHub (an App token); in AWS it only
    # needs its state.
    github = jsonencode({ Version = "2012-10-17", Statement = local.state_statements.github })
  }

  role_names = { for role in keys(local.role_subjects) : role => role == "plan" ? "terraform-plan" : "terraform-apply-${role}" }
}

resource "aws_iam_role" "terraform" {
  for_each = local.trust_policies

  name                 = local.role_names[each.key]
  path                 = "/terraform/"
  description          = "Terraform ${each.key == "plan" ? "plan (pull requests and main)" : "apply (environment infra-${each.key})"} of ${var.security_repository.owner}/${var.security_repository.name}."
  assume_role_policy   = each.value
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "terraform" {
  for_each = local.role_policies

  name   = local.role_names[each.key]
  role   = aws_iam_role.terraform[each.key].id
  policy = each.value
}

# Reads for refresh and plan, maintained by AWS as services add read actions.
# Not for the GitHub apply role: it reads nothing in AWS but its state.
resource "aws_iam_role_policy_attachment" "read_only" {
  for_each = toset(["plan", "account"])

  role       = aws_iam_role.terraform[each.key].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}
