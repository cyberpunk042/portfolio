# Amazon Inspector for the whole organisation: continuous vulnerability
# scanning of EC2 instances, ECR images and Lambda functions in every
# account. New accounts are enabled by the organisation configuration;
# existing accounts, the management account included, by the enabler.

locals {
  inspector = {
    ec2         = contains(var.inspector_resource_types, "EC2")
    ecr         = contains(var.inspector_resource_types, "ECR")
    lambda      = contains(var.inspector_resource_types, "LAMBDA")
    lambda_code = contains(var.inspector_resource_types, "LAMBDA_CODE")
  }
}

resource "aws_inspector2_organization_configuration" "this" {
  auto_enable {
    ec2         = local.inspector.ec2
    ecr         = local.inspector.ecr
    lambda      = local.inspector.lambda
    lambda_code = local.inspector.lambda_code
  }
}

resource "aws_inspector2_enabler" "organization" {
  account_ids    = local.active_accounts
  resource_types = var.inspector_resource_types

  depends_on = [aws_inspector2_organization_configuration.this]
}
