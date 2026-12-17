# CI holds credentials for the security account only. This root works in the
# log-archive account through the one role there that trusts the job's own
# role (bootstrap/roles.tf). Which one is the job's choice, not the
# configuration's: the profile `log-archive` is written by the workflow
# (.github/workflows/_root.yml) with terraform-plan in the plan job and
# terraform-apply in the apply job. A saved plan records the provider's
# settings; with a profile name instead of a role ARN, the reviewed plan
# can be applied by the apply role. Locally, define the profile yourself
# (README §6.4).
provider "aws" {
  region              = var.region
  profile             = "log-archive"
  allowed_account_ids = [var.accounts.log_archive]

  default_tags {
    tags = {
      managed-by = "terraform"
      stack      = "devsecops-enterprise"
      root       = "log-archive"
    }
  }
}
