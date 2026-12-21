# Every API call in every region, in an archive nobody can quietly edit:
# log file validation proves a file was not changed, Object Lock makes sure
# it was not deleted. This trail is what an investigation, or an auditor,
# reads.
#
# Accepted: no CloudWatch Logs copy of the trail. It would duplicate the
# logs at ingestion cost so that metric filters could alarm on them; here
# GuardDuty analyses these events and Security Hub's CIS controls check the
# trail's settings, and both reach people through alerting.tf.
#trivy:ignore:AWS-0162
resource "aws_cloudtrail" "account" {
  #checkov:skip=CKV_AWS_252:No SNS notification per log file: nobody reads one message per file. Findings reach people through Security Hub (alerting.tf).
  #checkov:skip=CKV2_AWS_10:No CloudWatch Logs copy: GuardDuty analyses the trail's events and Security Hub checks its settings (see above).
  name                          = local.names.trail
  s3_bucket_name                = aws_s3_bucket.archive.id
  kms_key_id                    = aws_kms_key.baseline.arn
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  # Management events, reads and writes. Data events (object reads, Lambda
  # invocations) are billed per event; GuardDuty's S3 protection already
  # analyses S3 data events for threats without storing them.
  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  depends_on = [aws_s3_bucket_policy.archive, aws_s3_bucket_object_lock_configuration.archive]
}

# Changes to the archive are management events in the trail it holds, but
# reading a log file is a data event, which the trail does not keep. S3
# server access logs (access-logs.tf) record who read or copied the audit
# log.
resource "aws_s3_bucket" "archive" {
  #checkov:skip=CKV_AWS_144:No cross-region copy in one account; Object Lock protects the copy that exists. DevSecOps · Enterprise centralises logs in a separate log-archive account.
  #checkov:skip=CKV2_AWS_62:No consumer for object events: CloudTrail writes a file every few minutes.
  bucket = local.names.archive_bucket

  # Object Lock can only be turned on when the bucket is created.
  object_lock_enabled = true

  lifecycle {
    prevent_destroy = true
  }
}

# Every new log version is locked for log_lock.days as soon as it is written.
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

resource "aws_s3_bucket_logging" "archive" {
  bucket        = aws_s3_bucket.archive.id
  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "${local.names.archive_bucket}/"

  # Keys grouped by day, so a question about one day lists one prefix.
  target_object_key_format {
    partitioned_prefix {
      partition_date_source = "EventTime"
    }
  }

  depends_on = [aws_s3_bucket_policy.access_logs]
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

# Object Lock requires versioning; it is enabled with the lock anyway and
# declared here so that nobody suspends it.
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
      kms_master_key_id = aws_kms_key.baseline.arn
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
  # Kept as a local so the tests can assert the document AWS receives.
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
        # This account's trail, into this account's prefix, only.
        Sid       = "CloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${local.archive_bucket_arn}/AWSLogs/${local.account_id}/*"
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.trail_arn
            "s3:x-amz-acl"  = "bucket-owner-full-control"
          }
        }
      },
    ]
  })
}

resource "aws_s3_bucket_policy" "archive" {
  bucket = aws_s3_bucket.archive.id
  policy = local.archive_bucket_policy

  depends_on = [aws_s3_bucket_public_access_block.archive]
}
