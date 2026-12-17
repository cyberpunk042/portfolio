# AWS Config in the management account. The organisation's StackSet
# (../security/config.tf) records every member account but, by design,
# never the management account, so the same recorder is set up here, with
# administrator credentials (README §6.5). Off until ../log-archive has
# created the history bucket and its key (log_archive_ready).

data "aws_kms_alias" "log" {
  provider = aws.log_archive
  count    = var.log_archive_ready ? 1 : 0

  name = local.names.log_key_alias
}

resource "aws_iam_role" "management_config" {
  count = var.log_archive_ready ? 1 : 0

  # The same name as in every member account: the history bucket and the
  # log key let this role, in an account of the organisation, write its own
  # account's prefix (../log-archive).
  name = local.names.config_recorder_role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "config.amazonaws.com" }
      Condition = { StringEquals = { "aws:SourceAccount" = var.accounts.management } }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "management_config" {
  count = var.log_archive_ready ? 1 : 0

  role       = aws_iam_role.management_config[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_iam_role_policy" "management_config_delivery" {
  count = var.log_archive_ready ? 1 : 0

  name = "delivery"
  role = aws_iam_role.management_config[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "OwnPrefix"
        Effect    = "Allow"
        Action    = ["s3:PutObject", "s3:PutObjectAcl"]
        Resource  = "${local.config_bucket_arn}/AWSLogs/${var.accounts.management}/Config/*"
        Condition = { StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" } }
      },
      { Sid = "BucketChecks", Effect = "Allow", Action = ["s3:GetBucketAcl", "s3:ListBucket"], Resource = local.config_bucket_arn },
      { Sid = "LogKey", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = data.aws_kms_alias.log[0].target_key_arn },
    ]
  })
}

resource "aws_config_configuration_recorder" "management" {
  count = var.log_archive_ready ? 1 : 0

  name     = "default"
  role_arn = aws_iam_role.management_config[0].arn

  # As in every member account (../security/templates/config-recorder.yaml).
  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }

  recording_mode {
    recording_frequency = "CONTINUOUS"
  }
}

resource "aws_config_delivery_channel" "management" {
  count = var.log_archive_ready ? 1 : 0

  name           = "default"
  s3_bucket_name = local.names.config_bucket
  s3_kms_key_arn = data.aws_kms_alias.log[0].target_key_arn

  snapshot_delivery_properties {
    delivery_frequency = "TwentyFour_Hours"
  }

  depends_on = [aws_config_configuration_recorder.management, aws_iam_role_policy.management_config_delivery]
}

resource "aws_config_configuration_recorder_status" "management" {
  count = var.log_archive_ready ? 1 : 0

  name       = aws_config_configuration_recorder.management[0].name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.management]
}
