# One repository per service, named after it: release.yml pushes
# ${ECR_REGISTRY}/<service>:<sha> and the GitOps overlays pin
# <service>@sha256:<digest>, so tags never move.
#
# Accepted: the AWS-managed key (aws/ecr) rather than a customer-managed
# one. Who may pull or push is decided by IAM and the repository policy
# below, not by the key; images are built from source and hold no secrets.
# A customer key would add a key policy for two consumer accounts to
# maintain, and no access control.
#trivy:ignore:AWS-0033
resource "aws_ecr_repository" "service" {
  for_each = local.services

  name                 = each.key
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
  }

  lifecycle {
    precondition {
      condition     = can(regex("^[a-z][a-z0-9-]{1,38}[a-z0-9]$", each.key))
      error_message = "Service names (services.yaml) are DNS labels: they also name the namespace <service>-<env>."
    }
  }
}

# Expire by count, never by age: production can run an image built weeks
# ago, and its rollback target must still exist. Only tagged images count;
# untagged objects are the provenance attestations attached to images (OCI
# referrers), which a lifecycle rule must not remove on their own.
resource "aws_ecr_lifecycle_policy" "service" {
  for_each = aws_ecr_repository.service

  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the ${var.image_retention_count} most recent images"
      selection = {
        tagStatus      = "tagged"
        tagPatternList = ["*"]
        countType      = "imageCountMoreThan"
        countNumber    = var.image_retention_count
      }
      action = { type = "expire" }
    }]
  })
}

# The clusters run in the workload accounts and pull from here. The policy
# delegates to those accounts, whose IAM decides which principal pulls: the
# EKS Auto Mode node role (AmazonEC2ContainerRegistryPullOnly). Pull only:
# images enter through the build role, from main.
resource "aws_ecr_repository_policy" "service" {
  for_each = aws_ecr_repository.service

  repository = each.value.name
  policy     = local.pull_policy
}

locals {
  pull_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "WorkloadAccountsPull"
      Effect = "Allow"
      Principal = {
        AWS = [for env in ["staging", "production"] : "arn:${local.partition}:iam::${var.accounts[env]}:root"]
      }
      Action = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
      ]
    }]
  })
}
