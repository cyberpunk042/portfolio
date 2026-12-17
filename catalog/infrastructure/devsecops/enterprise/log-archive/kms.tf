# The key of the organisation's audit logs: the CloudTrail archive and the
# Config history. It lives with the logs, in the log-archive account, so
# that the accounts the logs describe cannot manage it.
resource "aws_kms_key" "logs" {
  description             = "Organisation audit logs: CloudTrail archive and Config history."
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = local.key_policy

  # Deleting the key makes every log encrypted with it unreadable.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "logs" {
  name          = local.names.log_key_alias
  target_key_id = aws_kms_key.logs.key_id
}

locals {
  # Kept as a local so the tests can assert the document AWS receives.
  key_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Who else may use or manage the key is decided by IAM policies in
        # this account (administrators; terraform-apply, see bootstrap).
        Sid       = "AccountIamPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.log_archive}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        # The organisation trail, whose ARN is the management account's,
        # and nothing else CloudTrail does.
        Sid       = "CloudTrailEncryptLogs"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:GenerateDataKey*"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.trail_arn }
          StringLike = {
            "kms:EncryptionContext:aws:cloudtrail:arn" = "arn:${local.partition}:cloudtrail:*:${var.accounts.management}:trail/*"
          }
        }
      },
      {
        Sid       = "CloudTrailDescribeKey"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = { StringEquals = { "aws:SourceArn" = local.trail_arn } }
      },
      {
        # Each account's Config recorder role encrypts what it delivers.
        Sid       = "ConfigRecordersEncryptHistory"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource  = "*"
        Condition = local.config_recorders
      },
      {
        # Investigators in the security account read the logs; IAM policies
        # there decide who.
        Sid       = "SecurityAccountReadsLogs"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action    = ["kms:Decrypt", "kms:DescribeKey"]
        Resource  = "*"
      },
    ]
  })
}
