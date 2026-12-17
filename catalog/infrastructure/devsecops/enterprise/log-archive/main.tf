# The organisation trail's archive: every API call of every account, in an
# account none of them can administer. Log file validation (bootstrap/trail.tf)
# proves a file was not changed; Object Lock in COMPLIANCE mode makes sure
# it was not deleted, by anyone, for log_lock.days.

# Accepted: no S3 server access logs for the archive itself. They would need
# yet another bucket, and every change to this one is a management event in
# the trail it holds.
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "archive" {
  #checkov:skip=CKV_AWS_18:No access logs for the log archive: changes to it are management events in the trail itself (see above).
  #checkov:skip=CKV_AWS_144:No cross-region copy: the archive is already a separate account, under a COMPLIANCE lock. See README §8.
  #checkov:skip=CKV2_AWS_62:No consumer for object events: CloudTrail writes a file every few minutes.
  bucket = local.names.archive_bucket

  # Object Lock can only be turned on when the bucket is created.
  object_lock_enabled = true

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_object_lock_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id

  rule {
    default_retention {
      mode = var.log_lock.mode
      days = var.log_lock.days
    }
  }

  depends_on = [aws_s3_bucket_versioning.archive]
}

resource "aws_s3_bucket_public_access_block" "archive" {
  bucket = aws_s3_bucket.archive.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "archive" {
  bucket = aws_s3_bucket.archive.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Object Lock requires versioning; declared so that nobody suspends it.
resource "aws_s3_bucket_versioning" "archive" {
  bucket = aws_s3_bucket.archive.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.logs.arn
    }
    # CloudTrail writes many small files; a Bucket Key cuts the KMS requests
    # (and their cost) without changing who can decrypt.
    bucket_key_enabled = true
  }
}

# Logs expire after log_retention_days, never before their lock: the
# variable's validation keeps log_lock.days ≤ log_retention_days, and S3
# refuses to delete a locked version anyway.
resource "aws_s3_bucket_lifecycle_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.log_retention_days
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.archive]
}

locals {
  # Kept as a local so the tests can assert the document AWS receives. The
  # write statements follow the CloudTrail User Guide's organisation trail
  # bucket policy: the management account's own prefix and the
  # organisation's, for this trail only.
  archive_bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [local.archive_bucket_arn, "${local.archive_bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid       = "CloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = local.archive_bucket_arn
        Condition = { StringEquals = { "aws:SourceArn" = local.trail_arn } }
      },
      {
        Sid       = "CloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource = [
          "${local.archive_bucket_arn}/AWSLogs/${var.accounts.management}/*",
          "${local.archive_bucket_arn}/AWSLogs/${var.organization_id}/*",
        ]
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.trail_arn
            "s3:x-amz-acl"  = "bucket-owner-full-control"
          }
        }
      },
      {
        # Investigators in the security account read the logs; IAM policies
        # there decide who.
        Sid       = "SecurityAccountReadsLogs"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action    = ["s3:GetObject", "s3:ListBucket"]
        Resource  = [local.archive_bucket_arn, "${local.archive_bucket_arn}/*"]
      },
    ]
  })
}

resource "aws_s3_bucket_policy" "archive" {
  bucket = aws_s3_bucket.archive.id
  policy = local.archive_bucket_policy

  depends_on = [aws_s3_bucket_public_access_block.archive]
}
