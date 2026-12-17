output "archive_bucket" {
  description = "The organisation trail's bucket (bootstrap/trail.tf)."
  value       = aws_s3_bucket.archive.id
}

output "config_bucket" {
  description = "Every account's AWS Config delivery bucket."
  value       = aws_s3_bucket.config.id
}

output "log_key_arn" {
  description = "Key of both buckets. ../security/terraform.tfvars takes its ID (log_key_id) for the Config recorders' delivery channel."
  value       = aws_kms_key.logs.arn
}
