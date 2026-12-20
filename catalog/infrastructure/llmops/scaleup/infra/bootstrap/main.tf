data "azurerm_client_config" "current" {}

module "names" {
  source = "../modules/naming"

  name          = var.name
  unique_suffix = var.unique_suffix
}

locals {
  repo         = var.github_repository
  environments = toset(["staging", "production"])
  env          = module.names.environments

  # GitHub's `sub` claim, without its context. Entra ID compares the whole
  # subject exactly: no wildcard, so a new branch or environment never
  # inherits a trust by accident.
  subject_prefix = (
    var.oidc_subject_format == "immutable"
    ? "repo:${local.repo.owner}@${local.repo.owner_id}/${local.repo.name}@${local.repo.id}"
    : "repo:${local.repo.owner}/${local.repo.name}"
  )

  # One identity per role and environment. Each is trusted from exactly ONE
  # GitHub environment, so the environment's rules (branches, reviewers,
  # github.tf) decide who can become it. No identity trusts a bare branch or
  # pull_request subject.
  ci_identities = merge(
    {
      tf-plan = {
        name        = module.names.tf_plan_identity
        environment = "infra-plan"
        purpose     = "Terraform plan of every root (read-only)"
      }
    },
    merge([
      for env in local.environments : {
        "tf-apply-${env}" = {
          name        = local.env[env].tf_apply
          environment = "infra-${env}"
          purpose     = "Terraform apply of the ${env} root"
        }
        "ci-${env}" = {
          name        = local.env[env].ci
          environment = env == "staging" ? "evaluation" : "evaluation-production"
          purpose     = "Index builds, evaluations and canaries in ${env}"
        }
        "deploy-${env}" = {
          name        = local.env[env].deploy
          environment = env
          purpose     = "Releases to ${env}: new revisions and traffic"
        }
      }
    ]...),
  )

  # The application's own identities: no federation, used by the container
  # apps. They live here so the registry pull can be granted here.
  runtime_identities = { for env in local.environments : env => local.env[env].runtime }
}

# Four resource groups:
#   tfstate     the state (state.tf); administrators only
#   shared      the identities and the registry: what both environments use
#               and neither may change
#   staging     everything staging runs on; tf-apply-staging manages it
#   production  everything production runs on; tf-apply-production manages it
resource "azurerm_resource_group" "shared" {
  name     = module.names.shared_resource_group
  location = var.location
  tags     = var.tags
}

resource "azurerm_resource_group" "environment" {
  for_each = local.environments

  name     = local.env[each.key].resource_group
  location = var.location
  tags     = merge(var.tags, { environment = each.key })
}

resource "azurerm_user_assigned_identity" "ci" {
  for_each = local.ci_identities

  name                = each.value.name
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  tags                = merge(var.tags, { purpose = each.value.purpose })
}

resource "azurerm_federated_identity_credential" "github" {
  for_each = local.ci_identities

  name                      = "github-environment-${each.value.environment}"
  user_assigned_identity_id = azurerm_user_assigned_identity.ci[each.key].id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "${local.subject_prefix}:environment:${each.value.environment}"
}

resource "azurerm_user_assigned_identity" "runtime" {
  for_each = local.runtime_identities

  name                = each.value
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  tags                = merge(var.tags, { purpose = "The ${each.key} container app: search reads, gateway calls, image pulls" })
}
