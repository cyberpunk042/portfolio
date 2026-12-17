# A GitHub Actions runner inside the VPC, run by CodeBuild: the only way a
# workflow job reaches the private Kubernetes API (the gitops root). Each
# job gets a fresh build container that is discarded afterwards; nothing
# persists between jobs.
#
# A job asks for it with
#   runs-on: codebuild-<project>-${{ github.run_id }}-${{ github.run_attempt }}
# CodeBuild receives the WORKFLOW_JOB_QUEUED event through the webhook below
# and registers a just-in-time runner for that one job.
#
# What the runner is NOT: an identity. Its service role can write its own
# logs and nothing else; a job gets AWS and Kubernetes access only through
# the hub roles (OIDC), exactly as on a GitHub-hosted runner. Pull-request
# jobs therefore get read-only roles here too. What a job does gain is a
# network position in the VPC, which is why the API also requires IAM
# authentication and the cluster security group admits the runner on 443
# only (README §4).

resource "aws_security_group" "runner" {
  name        = local.runner_project
  description = "CodeBuild runner: no inbound; outbound HTTPS only."
  vpc_id      = module.network.vpc_id

  tags = { Name = local.runner_project }
}

# HTTPS to anywhere: GitHub (job assignment, checkout, actions), the
# Terraform registry and release downloads, AWS APIs, and the cluster API.
# Accepted: the destinations are public services without fixed addresses;
# the NAT gateways' flow logs record every connection.
#trivy:ignore:AWS-0104
resource "aws_vpc_security_group_egress_rule" "runner_https" {
  security_group_id = aws_security_group.runner.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS: GitHub, registries, AWS APIs, the cluster API"
}

resource "aws_cloudwatch_log_group" "runner" {
  name              = "/aws/codebuild/${local.runner_project}"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.platform.arn
}

resource "aws_iam_role" "runner" {
  name                 = local.runner_project
  path                 = "/platform/"
  description          = "CodeBuild service role of the ${local.name} runner: logs, network interfaces, the GitHub connection."
  permissions_boundary = local.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codebuild.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account_id }
        ArnLike      = { "aws:SourceArn" = "arn:${local.partition}:codebuild:${local.region}:${local.account_id}:project/${local.runner_project}" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "runner" {
  name   = "runner"
  role   = aws_iam_role.runner.id
  policy = local.runner_policy
}

locals {
  subnet_arns = [for id in module.network.private_subnet_ids : "arn:${local.partition}:ec2:${local.region}:${local.account_id}:subnet/${id}"]

  # Kept as a local so the tests can assert what the role may do.
  runner_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "OwnLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.runner.arn}:*"
      },
      {
        Sid      = "LogKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = aws_kms_key.platform.arn
      },
      {
        # Checkout and runner registration through the connection; no
        # GitHub token is stored in the account.
        Sid      = "GitHubConnection"
        Effect   = "Allow"
        Action   = ["codeconnections:GetConnectionToken", "codeconnections:GetConnection", "codeconnections:UseConnection"]
        Resource = data.aws_codestarconnections_connection.github.arn
      },
      {
        # Builds in a VPC: CodeBuild creates the build's network interface
        # with the service role. Describe calls take no resource.
        Sid    = "DescribeNetwork"
        Effect = "Allow"
        Action = [
          "ec2:DescribeDhcpOptions", "ec2:DescribeNetworkInterfaces",
          "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs",
          "ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface",
        ]
        Resource = "*"
      },
      {
        Sid      = "InterfacesInPrivateSubnetsOnly"
        Effect   = "Allow"
        Action   = "ec2:CreateNetworkInterfacePermission"
        Resource = "arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"
        Condition = {
          StringEquals = { "ec2:AuthorizedService" = "codebuild.amazonaws.com" }
          ArnEquals    = { "ec2:Subnet" = local.subnet_arns }
        }
      },
    ]
  })
}

# CodeBuild authenticates to GitHub with the account's connection. There is
# one such credential per account and region, for every project.
resource "aws_codebuild_source_credential" "github" {
  auth_type   = "CODECONNECTIONS"
  server_type = "GITHUB"
  token       = data.aws_codestarconnections_connection.github.arn
}

resource "aws_codebuild_project" "runner" {
  name          = local.runner_project
  description   = "GitHub Actions runner in the ${local.name} VPC, for ${var.infra_repository.owner}/${var.infra_repository.name} only."
  service_role  = aws_iam_role.runner.arn
  build_timeout = 60
  # Plans and applies of one root are serialised by the workflow; a few
  # roots may run side by side.
  concurrent_build_limit = 3
  encryption_key         = aws_kms_key.platform.arn

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_MEDIUM"
    image           = "aws/codebuild/amazonlinux-x86_64-standard:6.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false
  }

  # The repository whose jobs this runner takes: a project-level webhook
  # receives events from this repository only.
  source {
    type     = "GITHUB"
    location = "https://github.com/${var.infra_repository.owner}/${var.infra_repository.name}.git"
  }

  vpc_config {
    vpc_id             = module.network.vpc_id
    subnets            = module.network.private_subnet_ids
    security_group_ids = [aws_security_group.runner.id]
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.runner.name
      status     = "ENABLED"
    }

    s3_logs {
      status = "DISABLED"
    }
  }

  depends_on = [aws_codebuild_source_credential.github, aws_iam_role_policy.runner]
}

resource "aws_codebuild_webhook" "runner" {
  project_name = aws_codebuild_project.runner.name
  build_type   = "BUILD"

  filter_group {
    filter {
      type    = "EVENT"
      pattern = "WORKFLOW_JOB_QUEUED"
    }
  }
}
