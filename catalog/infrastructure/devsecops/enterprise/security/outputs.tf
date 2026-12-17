output "alerts_topic_arn" {
  description = "SNS topic of the organisation's security alerts; subscribe other endpoints (chat, paging) here."
  value       = aws_sns_topic.alerts.arn
}

output "guardduty_detector_id" {
  description = "The delegated administrator's GuardDuty detector."
  value       = aws_guardduty_detector.this.id
}

output "securityhub_policy_id" {
  description = "Security Hub configuration policy applied to the organisation root."
  value       = aws_securityhub_configuration_policy.baseline.id
}

output "config_aggregator_arn" {
  description = "AWS Config aggregator of every account."
  value       = aws_config_configuration_aggregator.organization.arn
}
