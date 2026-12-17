# Shared mock values for `terraform test` across this stack's modules:
#   mock_provider "aws" { source = "<relative path to this directory>" }
# Mock providers generate random strings for computed attributes; resources
# whose ARN or JSON is validated by the AWS provider need well-formed values.
mock_resource "aws_iam_role" {
  defaults = {
    arn = "arn:aws:iam::111122223333:role/platform/mock"
  }
}

mock_resource "aws_iam_policy" {
  defaults = {
    arn = "arn:aws:iam::111122223333:policy/mock"
  }
}

mock_resource "aws_cloudwatch_log_group" {
  defaults = {
    arn = "arn:aws:logs:ca-central-1:111122223333:log-group:mock"
  }
}

mock_resource "aws_kms_key" {
  defaults = {
    arn    = "arn:aws:kms:ca-central-1:111122223333:key/00000000-0000-0000-0000-000000000000"
    key_id = "00000000-0000-0000-0000-000000000000"
  }
}

mock_resource "aws_s3_bucket" {
  defaults = {
    arn = "arn:aws:s3:::mock-bucket"
  }
}

mock_resource "aws_eks_cluster" {
  defaults = {
    arn      = "arn:aws:eks:ca-central-1:111122223333:cluster/mock"
    endpoint = "https://MOCK.gr7.ca-central-1.eks.amazonaws.com"
  }
}

mock_resource "aws_ecr_repository" {
  defaults = {
    arn            = "arn:aws:ecr:ca-central-1:111122223333:repository/mock"
    registry_id    = "111122223333"
    repository_url = "111122223333.dkr.ecr.ca-central-1.amazonaws.com/mock"
  }
}

mock_resource "aws_iam_openid_connect_provider" {
  defaults = {
    arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
  }
}

mock_data "aws_caller_identity" {
  defaults = {
    account_id = "111122223333"
    arn        = "arn:aws:iam::111122223333:role/mock"
  }
}

mock_data "aws_region" {
  defaults = {
    name   = "ca-central-1"
    region = "ca-central-1"
  }
}

mock_data "aws_partition" {
  defaults = {
    partition  = "aws"
    dns_suffix = "amazonaws.com"
  }
}

mock_data "aws_availability_zones" {
  defaults = {
    names    = ["ca-central-1a", "ca-central-1b", "ca-central-1d"]
    zone_ids = ["cac1-az1", "cac1-az2", "cac1-az4"]
  }
}

mock_data "aws_iam_policy_document" {
  defaults = {
    json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }
}

mock_data "aws_eks_cluster" {
  defaults = {
    endpoint = "https://MOCK.gr7.ca-central-1.eks.amazonaws.com"
    certificate_authority = [{
      data = "bW9jaw==" # base64("mock"): the provider block decodes it
    }]
  }
}

mock_data "aws_codestarconnections_connection" {
  defaults = {
    arn               = "arn:aws:codeconnections:ca-central-1:111122223333:connection/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
    connection_status = "AVAILABLE"
    provider_type     = "GitHub"
  }
}

mock_resource "aws_eks_capability" {
  defaults = {
    arn = "arn:aws:eks:ca-central-1:111122223333:capability/mock/argocd/ARGOCD/00000000-0000-0000-0000-000000000000"
  }
}

mock_resource "aws_security_group" {
  defaults = {
    id  = "sg-0123456789abcdef0"
    arn = "arn:aws:ec2:ca-central-1:111122223333:security-group/sg-0123456789abcdef0"
  }
}

mock_resource "aws_vpc_endpoint" {
  defaults = {
    id = "vpce-0123456789abcdef0"
  }
}

mock_resource "aws_codebuild_project" {
  defaults = {
    arn = "arn:aws:codebuild:ca-central-1:111122223333:project/mock"
  }
}

mock_resource "aws_cloudwatch_log_delivery_destination" {
  defaults = {
    arn = "arn:aws:logs:ca-central-1:111122223333:delivery-destination:mock"
  }
}

mock_resource "aws_cloudwatch_log_delivery_source" {
  defaults = {
    arn = "arn:aws:logs:ca-central-1:111122223333:delivery-source:mock"
  }
}
