output "trail_arn" {
  description = "The account trail."
  value       = aws_cloudtrail.account.arn
}

output "archive_bucket" {
  description = "Object Lock archive of the CloudTrail logs."
  value       = aws_s3_bucket.archive.id
}

output "config_bucket" {
  description = "Bucket of the AWS Config history."
  value       = aws_s3_bucket.config.id
}

output "alerts_topic_arn" {
  description = "SNS topic of security alerts; subscribe other endpoints (chat, paging) here."
  value       = aws_sns_topic.alerts.arn
}

output "guardduty_detector_id" {
  description = "GuardDuty detector of var.region."
  value       = aws_guardduty_detector.this.id
}

output "securityhub_standards" {
  description = "Subscribed Security Hub standards (ARNs)."
  value       = sort([for s in aws_securityhub_standards_subscription.this : s.standards_arn])
}
