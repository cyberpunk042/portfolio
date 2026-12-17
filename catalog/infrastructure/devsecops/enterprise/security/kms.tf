# The alerts topic's key. An AWS-managed key would not do: EventBridge can
# only publish to an encrypted topic whose key policy lets it, which
# AWS-managed key policies never do.
resource "aws_kms_key" "alerts" {
  description             = "Security alerts topic."
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = local.alerts_key_policy
}

resource "aws_kms_alias" "alerts" {
  name          = local.names.alerts_key_alias
  target_key_id = aws_kms_key.alerts.key_id
}

locals {
  # Kept as a local so the tests can assert the document AWS receives.
  alerts_key_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Who else may use or manage the key is decided by IAM policies in
        # this account (administrators; terraform-apply-security).
        Sid       = "AccountIamPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${var.accounts.security}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "EventBridgePublishToTopic"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = ["kms:GenerateDataKey*", "kms:Decrypt"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:SourceAccount" = var.accounts.security } }
      },
    ]
  })
}
