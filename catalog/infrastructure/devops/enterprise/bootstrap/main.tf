# Three accounts, one baseline each (modules/account-baseline): the state
# bucket's settings and key, the platform boundary, terraform-plan and
# terraform-apply. The two workload accounts also get the GitHub connection
# that their in-VPC runner and Argo CD use.
#
# The baselines' roles trust the hub roles by ARN, taken from the hub
# modules so IAM sees the hub roles exist before it is asked to trust them.
#
# Names here are a contract with the other roots, which rebuild ARNs from
# account IDs instead of reading this root's state:
#   arn:aws:iam::<account>:role/terraform/terraform-{plan,apply}
#   arn:aws:iam::<account>:policy/platform-boundary
#   arn:aws:iam::<shared>:role/terraform/hub-{plan,apply-<scope>}
#   cluster platform-<env>, Argo CD capability role platform-<env>-argocd
locals {
  workload_scopes = ["staging", "production"]
  scopes          = concat(["shared"], local.workload_scopes)

  cluster_names = { for env in local.workload_scopes : env => "platform-${env}" }

  # Services the apply role of a workload account passes /platform/ roles
  # to: the cluster and node roles (EKS, EC2 for Auto Mode nodes), the flow
  # log role and the runner's service role.
  workload_pass_role_services = [
    "codebuild.amazonaws.com",
    "ec2.amazonaws.com",
    "eks.amazonaws.com",
    "vpc-flow-logs.amazonaws.com",
  ]
}

module "shared_account" {
  source    = "../modules/account-baseline"
  providers = { aws = aws.shared }

  scope              = "shared"
  state_bucket       = var.state_buckets.shared
  hub_plan_role_arn  = module.hub_plan.arn
  hub_apply_role_arn = module.hub_apply["shared"].arn
}

module "staging_account" {
  source    = "../modules/account-baseline"
  providers = { aws = aws.staging }

  scope              = "staging"
  state_bucket       = var.state_buckets.staging
  hub_plan_role_arn  = module.hub_plan.arn
  hub_apply_role_arn = module.hub_apply["staging"].arn
  github_connection  = true
  pass_role_services = local.workload_pass_role_services
  # iam:PassedToService for EKS capabilities is not documented: this one
  # role, by exact name, instead of a service condition.
  pass_role_unconditioned = ["${local.cluster_names.staging}-argocd"]
}

module "production_account" {
  source    = "../modules/account-baseline"
  providers = { aws = aws.production }

  scope                   = "production"
  state_bucket            = var.state_buckets.production
  hub_plan_role_arn       = module.hub_plan.arn
  hub_apply_role_arn      = module.hub_apply["production"].arn
  github_connection       = true
  pass_role_services      = local.workload_pass_role_services
  pass_role_unconditioned = ["${local.cluster_names.production}-argocd"]
}

# The state buckets exist before Terraform can run (README §6.1); these
# blocks adopt them on the first apply. Import blocks live in the root.
import {
  to = module.shared_account.aws_s3_bucket.state
  id = var.state_buckets.shared
}

import {
  to = module.staging_account.aws_s3_bucket.state
  id = var.state_buckets.staging
}

import {
  to = module.production_account.aws_s3_bucket.state
  id = var.state_buckets.production
}
