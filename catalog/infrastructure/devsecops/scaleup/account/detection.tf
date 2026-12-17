# Threat detection, vulnerability scanning and access analysis. Every finding
# lands in Security Hub (securityhub.tf); alerting.tf decides which reach a
# person.

# GuardDuty analyses CloudTrail management events, VPC flow logs and DNS
# queries without any agent or log configuration of ours, then each enabled
# protection plan below.
resource "aws_guardduty_detector" "this" {
  #checkov:skip=CKV2_AWS_3:A standalone account has no organization to enable GuardDuty for. DevSecOps · Enterprise enables it organization-wide from a delegated administrator.
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
}

# Every plan is managed explicitly, so none is left to whatever the account's
# default happens to be. Runtime Monitoring also says which agents GuardDuty
# manages itself (EKS add-on, ECS Fargate sidecar, EC2 through SSM).
resource "aws_guardduty_detector_feature" "this" {
  for_each = var.guardduty_features

  detector_id = aws_guardduty_detector.this.id
  name        = each.key
  status      = each.value

  dynamic "additional_configuration" {
    for_each = each.key == "RUNTIME_MONITORING" ? var.runtime_agent_management : {}
    content {
      name   = additional_configuration.key
      status = additional_configuration.value
    }
  }
}

# Continuous vulnerability scanning: ECR images on push and when new CVEs are
# published, EC2 instances (agentless or through SSM), Lambda functions. The
# DevSecOps · Scale-up pipeline scans an image when it is built; Inspector
# keeps scanning it while it is deployed.
resource "aws_inspector2_enabler" "this" {
  account_ids    = [local.account_id]
  resource_types = var.inspector_resource_types
}

# Resources shared with another account or the public: a bucket policy, a
# role trust, a KMS key policy, a snapshot. Free.
resource "aws_accessanalyzer_analyzer" "external" {
  analyzer_name = local.names.analyzer
  type          = "ACCOUNT"
}

# Roles, users, access keys, passwords and permissions not used for
# unused_access_days: what to remove before someone else uses it. Billed per
# role and user analysed.
resource "aws_accessanalyzer_analyzer" "unused" {
  count = var.unused_access_days == null ? 0 : 1

  analyzer_name = local.names.unused_analyzer
  type          = "ACCOUNT_UNUSED_ACCESS"

  configuration {
    unused_access {
      unused_access_age = var.unused_access_days
    }
  }
}
