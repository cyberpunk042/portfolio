# The organisation trail: every API call of every account in every region,
# delivered to ../log-archive's archive (Object Lock, COMPLIANCE).
#
# It is managed here, from the management account, not by ../security as
# the CloudTrail delegated administrator would allow: an organisation trail
# is always owned by the management account, and with the AWS provider
# 6.75 a delegated administrator's create fails its read-back
# ("Account number does not match caller's account") and leaves the trail
# tainted (hashicorp/terraform-provider-aws#51505, open). The trail changes
# rarely; an administrator applying it is the price of a working create.
# The protect-security-baseline SCP keeps every member account from
# stopping or changing it.
#
# Accepted: no CloudWatch Logs copy. GuardDuty analyses these events for the
# whole organisation and Security Hub's CIS controls check the trail's
# settings; both reach people through ../security/alerting.tf.
#trivy:ignore:AWS-0162
resource "aws_cloudtrail" "organization" {
  #checkov:skip=CKV_AWS_252:No SNS notification per log file: nobody reads one message per file. Findings reach people through Security Hub.
  #checkov:skip=CKV2_AWS_10:No CloudWatch Logs copy: GuardDuty analyses the trail's events and Security Hub checks its settings (see above).
  count = var.log_archive_ready ? 1 : 0

  name                          = local.names.trail
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  s3_bucket_name                = local.names.archive_bucket
  kms_key_id                    = data.aws_kms_alias.log[0].target_key_arn

  # Management events, reads and writes. Data events are billed per event;
  # GuardDuty's S3 protection already analyses S3 data events.
  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  depends_on = [aws_organizations_organization.this]
}
