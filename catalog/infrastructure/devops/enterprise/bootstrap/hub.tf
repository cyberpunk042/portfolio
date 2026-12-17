# The only place GitHub's OIDC tokens are accepted: the shared-services
# account. A workflow job gets a hub role here, then chains into the target
# account's terraform-plan or terraform-apply (modules/account-baseline),
# which trusts that hub role alone.
#
#   hub-plan                pull requests, main     → terraform-plan of all
#                           (and schedules on main)   three accounts
#   hub-apply-<scope>       environment:infra-<scope> → terraform-apply of
#                                                     that account only
#
# So "who can change production" is one trust policy, here: a job of the
# infra-production environment (branch main, a change approver other than
# the author), of the infrastructure repository.
resource "aws_iam_openid_connect_provider" "github" {
  provider = aws.shared

  # AWS validates the issuer's certificate itself; no thumbprint is pinned.
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  hub_path = "/terraform/"
  target_role_arns = {
    for scope in local.scopes : scope => {
      plan  = "arn:aws:iam::${var.accounts[scope]}:role/terraform/terraform-plan"
      apply = "arn:aws:iam::${var.accounts[scope]}:role/terraform/terraform-apply"
    }
  }

  # Kept as locals so the tests can assert the documents AWS receives.
  hub_policies = merge(
    {
      plan = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ChainToPlanRoles"
          Effect   = "Allow"
          Action   = ["sts:AssumeRole", "sts:TagSession"]
          Resource = [for scope in local.scopes : local.target_role_arns[scope].plan]
        }]
      })
    },
    {
      for scope in local.scopes : "apply-${scope}" => jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ChainToOwnApplyRole"
          Effect   = "Allow"
          Action   = ["sts:AssumeRole", "sts:TagSession"]
          Resource = local.target_role_arns[scope].apply
        }]
      })
    },
  )
}

module "hub_plan" {
  source = "../modules/github-oidc-role"
  providers = {
    aws = aws.shared
  }

  name           = "hub-plan"
  description    = "Entry point of ${var.infra_repository.owner}/${var.infra_repository.name} for plans: pull requests and main."
  path           = local.hub_path
  repository     = var.infra_repository
  subject_format = var.subject_format
  # main covers pushes, the production change workflow's plan and the
  # nightly drift detection (scheduled runs use the default branch).
  subject_contexts         = ["pull_request", "ref:refs/heads/main"]
  oidc_provider_arn        = aws_iam_openid_connect_provider.github.arn
  permissions_boundary_arn = module.shared_account.boundary_arn
  policy_json              = local.hub_policies.plan
}

module "hub_apply" {
  source   = "../modules/github-oidc-role"
  for_each = toset(local.scopes)
  providers = {
    aws = aws.shared
  }

  name                     = "hub-apply-${each.key}"
  description              = "Entry point of ${var.infra_repository.owner}/${var.infra_repository.name} for applies to the ${each.key} account."
  path                     = local.hub_path
  repository               = var.infra_repository
  subject_format           = var.subject_format
  subject_contexts         = ["environment:infra-${each.key}"]
  oidc_provider_arn        = aws_iam_openid_connect_provider.github.arn
  permissions_boundary_arn = module.shared_account.boundary_arn
  policy_json              = local.hub_policies["apply-${each.key}"]
}
