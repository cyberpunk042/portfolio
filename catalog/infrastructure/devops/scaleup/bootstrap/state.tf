# The bucket that holds every state file of this repository. It is created by
# hand once (README §6.1) because Terraform needs it before it can run; this
# import block adopts it on the first apply, after which Terraform enforces
# the settings below like any other resource.
import {
  to = aws_s3_bucket.state
  id = var.state_bucket
}

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket

  # Losing this bucket loses track of every resource.
  lifecycle {
    prevent_destroy = true
  }
}

# State files contain resource attributes, some of them sensitive. A
# customer-managed key adds a second permission (kms:Decrypt) to read them
# and a CloudTrail record of every decryption.
resource "aws_kms_key" "state" {
  description             = "Terraform state (${var.state_bucket})"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "state" {
  name          = "alias/terraform-state"
  target_key_id = aws_kms_key.state.key_id
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.state.arn
    }
    # One data key per bucket instead of one KMS call per object.
    bucket_key_enabled = true
  }
}

# Every write is a new object version: a bad apply is rolled back by
# restoring the previous version.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"

    filter {}

    # Keep 90 days of history, and always the last 50 versions.
    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 50
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ACLs off: access is decided by IAM and the bucket policy only.
resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [local.state_bucket_arn, "${local.state_bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }],
      # Each apply role reads and writes its own prefix only. PowerUserAccess
      # would otherwise let staging read production's state.
      [for scope in sort(local.scopes) : {
        Sid         = "ApplyRole${title(scope)}OwnPrefixOnly"
        Effect      = "Deny"
        Principal   = "*"
        Action      = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        NotResource = "${local.state_bucket_arn}/${scope}/*"
        Condition = {
          ArnEquals = { "aws:PrincipalArn" = module.apply_role[scope].arn }
        }
      }],
    )
  })

  depends_on = [aws_s3_bucket_public_access_block.state]
}
