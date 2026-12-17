# The identities GitHub Actions uses to run Terraform in this repository.
# GitHub's OIDC tokens are accepted in the security account only; nothing CI
# runs as exists in the management account.
#
#   security account
#     terraform-plan                pull_request, main   ReadOnlyAccess, every
#                                                        state, chains to the
#                                                        log-archive plan role
#     terraform-apply-log-archive   environment:infra-log-archive
#                                                        its state; chains to
#                                                        log-archive's
#                                                        terraform-apply
#     terraform-apply-security      environment:infra-security
#                                                        the security
#                                                        services, by name
#     terraform-apply-organization  environment:infra-organization
#                                                        SCPs, RCPs and EC2
#                                                        declarative policies
#                                                        (the delegation
#                                                        policy is the outer
#                                                        limit)
#     terraform-apply-github        environment:infra-github
#                                                        its state only
#   log-archive account
#     terraform-plan                ← security terraform-plan only
#     terraform-apply               ← security terraform-apply-log-archive only
#
# No role can create or change an IAM user, role or policy. Every role lives
# under /terraform/, which the protect-security-baseline SCP puts out of
# reach of everyone else in the organisation.

resource "aws_iam_openid_connect_provider" "github" {
  provider = aws.security

  # AWS validates the issuer's certificate itself; no thumbprint is pinned.
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  arn = {
    security    = "arn:${local.partition}:iam::${var.accounts.security}"
    log_archive = "arn:${local.partition}:iam::${var.accounts.log_archive}"
  }

  security_roles = {
    plan                 = { name = "terraform-plan", subjects = ["pull_request", "ref:refs/heads/main"] }
    "apply-log-archive"  = { name = "terraform-apply-log-archive", subjects = ["environment:infra-log-archive"] }
    "apply-security"     = { name = "terraform-apply-security", subjects = ["environment:infra-security"] }
    "apply-organization" = { name = "terraform-apply-organization", subjects = ["environment:infra-organization"] }
    "apply-github"       = { name = "terraform-apply-github", subjects = ["environment:infra-github"] }
  }

  # Roles whose plans and refreshes read AWS; the others only hold state or
  # chain into another account.
  read_only_roles = toset(["plan", "apply-security", "apply-organization"])

  log_archive_role_arns = {
    plan  = "${local.arn.log_archive}:role/terraform/terraform-plan"
    apply = "${local.arn.log_archive}:role/terraform/terraform-apply"
  }

  # Kept as locals so the tests assert the documents AWS receives.
  security_trust_policies = {
    for key, role in local.security_roles : key => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid       = "GitHubActionsOIDC"
        Effect    = "Allow"
        Action    = "sts:AssumeRoleWithWebIdentity"
        Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = [for context in role.subjects : "${local.subject_prefix}:${context}"]
          }
        }
      }]
    })
  }

  # Each log-archive role trusts exactly one role of the security account.
  log_archive_trust_policies = {
    for key, source in { plan = "terraform-plan", apply = "terraform-apply-log-archive" } : key => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid       = "FromSecurityAccount"
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = "${local.arn.security}:role/terraform/${source}" }
      }]
    })
  }

  state_key_use = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]

  own_state = {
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

  # Only usage of the state key, never its administration.
  not_the_state_key = {
    Sid       = "NotTheStateKey"
    Effect    = "Deny"
    NotAction = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:DescribeKey"]
    Resource  = aws_kms_key.state.arn
  }

  region_arn = {
    events = "arn:${local.partition}:events:${var.region}:${var.accounts.security}"
    sns    = "arn:${local.partition}:sns:${var.region}:${var.accounts.security}"
    kms    = "arn:${local.partition}:kms:${var.region}:${var.accounts.security}"
    aa     = "arn:${local.partition}:access-analyzer:${var.region}:${var.accounts.security}"
  }

  security_statements = [
    {
      # No resource-level permissions for most of their configuration
      # actions; confined to security services.
      Sid      = "SecurityServices"
      Effect   = "Allow"
      Action   = ["guardduty:*", "securityhub:*", "inspector2:*", "config:*"]
      Resource = "*"
    },
    {
      Sid      = "Analyzers"
      Effect   = "Allow"
      Action   = "access-analyzer:*"
      Resource = ["${local.region_arn.aa}:analyzer/${local.names.analyzer}", "${local.region_arn.aa}:analyzer/${local.names.unused_analyzer}"]
    },
    {
      # The Config recorder StackSet. Service-managed StackSets live in the
      # management account, whoever creates them, hence the account
      # wildcard; the name is the limit.
      Sid    = "ConfigStackSet"
      Effect = "Allow"
      Action = "cloudformation:*"
      Resource = [
        "arn:${local.partition}:cloudformation:*:*:stackset/${local.names.config_stack_set}:*",
        "arn:${local.partition}:cloudformation:*:*:stackset-target/${local.names.config_stack_set}:*",
      ]
    },
    {
      Sid      = "FindingsRules"
      Effect   = "Allow"
      Action   = "events:*"
      Resource = ["${local.region_arn.events}:rule/${local.names.findings_rule}", "${local.region_arn.events}:rule/${local.names.root_rule}"]
    },
    {
      Sid      = "AlertsTopic"
      Effect   = "Allow"
      Action   = "sns:*"
      Resource = "${local.region_arn.sns}:${local.names.alerts_topic}"
    },
    {
      Sid      = "CreateKey"
      Effect   = "Allow"
      Action   = ["kms:CreateKey", "kms:TagResource"]
      Resource = "*"
    },
    {
      Sid      = "ManageKeys"
      Effect   = "Allow"
      Action   = "kms:*"
      Resource = "${local.region_arn.kms}:key/*"
    },
    {
      Sid      = "AlertsKeyAlias"
      Effect   = "Allow"
      Action   = ["kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"]
      Resource = "${local.region_arn.kms}:${local.names.alerts_key_alias}"
    },
    local.not_the_state_key,
    {
      Sid       = "PassAggregatorRole"
      Effect    = "Allow"
      Action    = "iam:PassRole"
      Resource  = aws_iam_role.config_aggregator.arn
      Condition = { StringEquals = { "iam:PassedToService" = "config.amazonaws.com" } }
    },
    {
      Sid      = "ServiceLinkedRoles"
      Effect   = "Allow"
      Action   = "iam:CreateServiceLinkedRole"
      Resource = "*"
      Condition = {
        StringEquals = {
          "iam:AWSServiceName" = [
            "access-analyzer.amazonaws.com",
            "guardduty.amazonaws.com",
            "inspector2.amazonaws.com",
            "malware-protection.guardduty.amazonaws.com",
            "securityhub.amazonaws.com",
          ]
        }
      }
    },
  ]

  organization_statements = [{
    # The delegation policy (main.tf) allows these three policy
    # types only, whatever this statement says.
    Sid    = "GuardrailPolicies"
    Effect = "Allow"
    Action = [
      "organizations:CreatePolicy", "organizations:UpdatePolicy", "organizations:DeletePolicy",
      "organizations:AttachPolicy", "organizations:DetachPolicy",
      "organizations:TagResource", "organizations:UntagResource",
    ]
    Resource = "*"
  }]

  security_role_policies = {
    plan = jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Sid = "ListState", Effect = "Allow", Action = "s3:ListBucket", Resource = local.state_bucket_arn },
        { Sid = "ReadState", Effect = "Allow", Action = "s3:GetObject", Resource = "${local.state_bucket_arn}/*" },
        # A plan takes the lock like any run; it cannot write a state file.
        { Sid = "Lock", Effect = "Allow", Action = ["s3:PutObject", "s3:DeleteObject"], Resource = "${local.state_bucket_arn}/*.tflock" },
        { Sid = "StateKey", Effect = "Allow", Action = local.state_key_use, Resource = aws_kms_key.state.arn },
        { Sid = "ChainToLogArchivePlan", Effect = "Allow", Action = "sts:AssumeRole", Resource = local.log_archive_role_arns.plan },
      ]
    })
    "apply-log-archive" = jsonencode({
      Version = "2012-10-17"
      Statement = concat(local.own_state["log-archive"], [
        { Sid = "ChainToLogArchiveApply", Effect = "Allow", Action = "sts:AssumeRole", Resource = local.log_archive_role_arns.apply },
      ])
    })
    "apply-security"     = jsonencode({ Version = "2012-10-17", Statement = concat(local.own_state.security, local.security_statements) })
    "apply-organization" = jsonencode({ Version = "2012-10-17", Statement = concat(local.own_state.organization, local.organization_statements) })
    "apply-github"       = jsonencode({ Version = "2012-10-17", Statement = local.own_state.github })
  }

  archive_bucket_arn = "arn:${local.partition}:s3:::${local.names.archive_bucket}"
  config_bucket_arn  = "arn:${local.partition}:s3:::${local.names.config_bucket}"
  log_buckets        = [local.archive_bucket_arn, "${local.archive_bucket_arn}/*", local.config_bucket_arn, "${local.config_bucket_arn}/*"]
  log_archive_kms    = "arn:${local.partition}:kms:${var.region}:${var.accounts.log_archive}"

  log_archive_apply_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "LogBuckets", Effect = "Allow", Action = "s3:*", Resource = local.log_buckets },
      {
        # Nothing Terraform runs as may shorten a lock, delete a log or
        # remove a log bucket. Explicit, so it also overrides any bucket
        # policy.
        Sid      = "ProtectAuditLogs"
        Effect   = "Deny"
        Action   = ["s3:BypassGovernanceRetention", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:DeleteBucket"]
        Resource = local.log_buckets
      },
      { Sid = "CreateKey", Effect = "Allow", Action = ["kms:CreateKey", "kms:TagResource"], Resource = "*" },
      { Sid = "ManageKeys", Effect = "Allow", Action = "kms:*", Resource = "${local.log_archive_kms}:key/*" },
      { Sid = "LogKeyAlias", Effect = "Allow", Action = ["kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"], Resource = "${local.log_archive_kms}:${local.names.log_key_alias}" },
    ]
  })
}

resource "aws_iam_role" "security" {
  provider = aws.security
  for_each = local.security_roles

  name                 = each.value.name
  path                 = "/terraform/"
  description          = "Terraform ${each.key} of ${var.security_repository.owner}/${var.security_repository.name} (${join(", ", each.value.subjects)})."
  assume_role_policy   = local.security_trust_policies[each.key]
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "security" {
  provider = aws.security
  for_each = local.security_role_policies

  name   = local.security_roles[each.key].name
  role   = aws_iam_role.security[each.key].id
  policy = each.value
}

resource "aws_iam_role_policy_attachment" "security_read_only" {
  provider = aws.security
  for_each = local.read_only_roles

  role       = aws_iam_role.security[each.key].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role" "log_archive" {
  provider = aws.log_archive
  for_each = local.log_archive_trust_policies

  name                 = "terraform-${each.key}"
  path                 = "/terraform/"
  description          = "Terraform ${each.key} of ../log-archive, assumed from the security account only."
  assume_role_policy   = each.value
  max_session_duration = 3600

  # The trust names a role of the security account, which must exist first.
  depends_on = [aws_iam_role.security]
}

resource "aws_iam_role_policy" "log_archive_apply" {
  provider = aws.log_archive

  name   = "terraform-apply"
  role   = aws_iam_role.log_archive["apply"].id
  policy = local.log_archive_apply_policy
}

resource "aws_iam_role_policy_attachment" "log_archive_read_only" {
  provider = aws.log_archive
  for_each = aws_iam_role.log_archive

  role       = each.value.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

# The role the organisation's Config aggregator uses to list accounts
# (../security/config.tf). Created here because no CI role may create roles.
resource "aws_iam_role" "config_aggregator" {
  provider = aws.security

  name = local.names.config_aggregator_role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "config.amazonaws.com" }
      Condition = { StringEquals = { "aws:SourceAccount" = var.accounts.security } }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config_aggregator" {
  provider = aws.security

  role       = aws_iam_role.config_aggregator.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWSConfigRoleForOrganizations"
}
