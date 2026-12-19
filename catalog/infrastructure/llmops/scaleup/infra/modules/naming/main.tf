# Every name and address of the stack, derived from two inputs. The
# bootstrap and both environments call this module, so a name the bootstrap
# writes into a GitHub variable is, by construction, the name the
# environment creates. No provider: names only.

terraform {
  required_version = ">= 1.11, < 2.0"
}

locals {
  environments = toset(["staging", "production"])

  per_environment = {
    for env in local.environments : env => {
      resource_group = "rg-${var.name}-${env}"
      # Globally unique: DNS names.
      foundry   = "ais-${var.name}-${env}-${var.unique_suffix}"
      search    = "srch-${var.name}-${env}-${var.unique_suffix}"
      gateway   = "apim-${var.name}-${env}-${var.unique_suffix}"
      logs      = "log-${var.name}-${env}"
      insights  = "appi-${var.name}-${env}"
      cae       = "cae-${var.name}-${env}"
      app       = "ca-${var.name}-${env}"
      project   = "assistant"
      api_path  = "llm"
      runtime   = "id-${var.name}-app-${env}"
      ci        = "id-${var.name}-ci-${env}"
      deploy    = "id-${var.name}-deploy-${env}"
      tf_apply  = "id-${var.name}-tf-apply-${env}"
      state_key = "${env}.tfstate"
    }
  }
}
