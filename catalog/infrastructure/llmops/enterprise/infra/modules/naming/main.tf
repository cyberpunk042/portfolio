# Every name and address of the stack, derived from two inputs. The
# bootstrap and both environments call this module, so a name the bootstrap
# writes into a GitHub variable is, by construction, the name the
# environment creates. No provider: names only.
#
# Subnets, private DNS zones and the addresses inside the network are named
# here too, because the bootstrap creates them and the environments look them
# up by name.

terraform {
  required_version = ">= 1.11, < 2.0"
}

locals {
  environments = toset(["staging", "production"])

  per_environment = {
    for env in local.environments : env => {
      resource_group = "rg-${var.name}-${env}"
      network_group  = "rg-${var.name}-${env}-network"
      # Globally unique: DNS names.
      foundry        = "ais-${var.name}-${env}-${var.unique_suffix}"
      content_safety = "cs-${var.name}-${env}-${var.unique_suffix}"
      search         = "srch-${var.name}-${env}-${var.unique_suffix}"
      gateway        = "apim-${var.name}-${env}-${var.unique_suffix}"
      # The environment's network (modules/landing-zone, bootstrap).
      vnet             = "vnet-${var.name}-${env}"
      runner_settings  = "ghns-${var.name}-${env}"
      runner_nat       = "ng-${var.name}-${env}-runners"
      runner_public_ip = "pip-${var.name}-${env}-runners"
      logs             = "log-${var.name}-${env}"
      insights         = "appi-${var.name}-${env}"
      cae              = "cae-${var.name}-${env}"
      app              = "ca-${var.name}-${env}"
      project          = "assistant"
      api_path         = "llm"
      runtime          = "id-${var.name}-app-${env}"
      ci               = "id-${var.name}-ci-${env}"
      deploy           = "id-${var.name}-deploy-${env}"
      tf_apply         = "id-${var.name}-tf-apply-${env}"
      state_key        = "${env}.tfstate"
    }
  }
}
