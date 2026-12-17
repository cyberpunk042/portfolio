data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  iam_prefix = "arn:${local.partition}:iam::${local.account_id}"

  # Names bootstrap/main.tf relies on.
  name = "platform-${var.environment}"

  # Created by bootstrap/ (modules/account-baseline) under fixed names.
  permissions_boundary_arn = "${local.iam_prefix}:policy/platform-boundary"
  terraform_apply_role_arn = "${local.iam_prefix}:role/terraform/terraform-apply"
  terraform_plan_role_arn  = "${local.iam_prefix}:role/terraform/terraform-plan"

  # The namespaces Argo CD deploys to: one per service, <service>-<env>,
  # the names the GitOps overlays use. The gitops root creates them.
  app_namespaces = sort([for s in var.services : "${s}-${var.environment}"])

  # Bootstrap allows the apply role to pass exactly this role name to the
  # capability (bootstrap/main.tf): a contract.
  argocd_role_name = "${local.name}-argocd"

  # The label a workflow job uses to run on this environment's runner:
  #   runs-on: codebuild-<runner_project>-${{ github.run_id }}-${{ github.run_attempt }}
  runner_project = "${local.name}-runner"
}

# The account's GitHub connection, created by bootstrap and approved by an
# administrator in the console. Until it is AVAILABLE neither the runner nor
# Argo CD can read GitHub, so the plan stops here with the reason.
data "aws_codestarconnections_connection" "github" {
  name = "github"

  lifecycle {
    postcondition {
      condition     = self.connection_status == "AVAILABLE"
      error_message = "The GitHub connection is ${self.connection_status}: complete its handshake in the console (README §6.3)."
    }
  }
}
