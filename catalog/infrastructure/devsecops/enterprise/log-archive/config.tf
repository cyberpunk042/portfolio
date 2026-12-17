# The organisation's AWS Config history: every account's recorder delivers
# here, each under its own AWSLogs/<account>/Config/ prefix.
#
# No Object Lock: AWS Config does not deliver to a bucket whose Object Lock
# has a default retention (AWS Config Developer Guide, "Managing the
# delivery channel"). Versioning, the account boundary and the apply role's
# ProtectAuditLogs deny (bootstrap) protect it instead.

# Accepted: no access logs for the history bucket, for the same reason as
# the archive (main.tf).
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "config" {
  #checkov:skip=CKV_AWS_18:No access logs for the Config history: changes to the bucket are management events in the organisation trail.
  #checkov:skip=CKV_AWS_144:No cross-region copy: the history is already in a separate account. See README §8.
  #checkov:skip=CKV2_AWS_62:No consumer for object events: Config delivers on its own schedule.
  bucket = local.names.config_bucket

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "config" {
  bucket = aws_s3_bucket.config.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "config" {
  bucket = aws_s3_bucket.config.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "config" {
  bucket = aws_s3_bucket.config.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "config" {
  bucket = aws_s3_bucket.config.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.logs.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "config" {
  bucket = aws_s3_bucket.config.id

  rule {
    id     = "expire-history"
    status = "Enabled"

    filter {}

    expiration {
      days = var.log_retention_days
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.config]
}

locals {
  # Kept as a local so the tests can assert the document AWS receives.
  # The recorder roles, not AWS Config's service principal: conditions on
  # the organisation only work for roles (AWS Config Developer Guide,
  # "Permissions for the Amazon S3 Bucket"). No statement grants
  # config.amazonaws.com, so a delivery that falls back to it fails loudly.
  config_bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [local.config_bucket_arn, "${local.config_bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid       = "ConfigRecordersBucketChecks"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = ["s3:GetBucketAcl", "s3:ListBucket"]
        Resource  = local.config_bucket_arn
        Condition = local.config_recorders
      },
      {
        # Each account's recorder writes its own account's prefix only:
        # aws:PrincipalAccount is the account of the role writing.
        Sid       = "ConfigRecordersWriteOwnPrefix"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = ["s3:PutObject", "s3:PutObjectAcl"]
        Resource  = "${local.config_bucket_arn}/AWSLogs/$${aws:PrincipalAccount}/Config/*"
        Condition = merge(local.config_recorders, {
          StringEquals = merge(local.config_recorders.StringEquals, { "s3:x-amz-acl" = "bucket-owner-full-control" })
        })
      },
      {
        Sid       = "SecurityAccountReadsHistory"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action    = ["s3:GetObject", "s3:ListBucket"]
        Resource  = [local.config_bucket_arn, "${local.config_bucket_arn}/*"]
      },
    ]
  })
}

resource "aws_s3_bucket_policy" "config" {
  bucket = aws_s3_bucket.config.id
  policy = local.config_bucket_policy

  depends_on = [aws_s3_bucket_public_access_block.config]
}
