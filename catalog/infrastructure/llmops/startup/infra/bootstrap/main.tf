data "azurerm_client_config" "current" {}

locals {
  repo = var.github_repository

  # GitHub's `sub` claim, without its context. Entra ID compares the whole
  # subject exactly: no wildcard, so a new branch or environment never
  # inherits a trust by accident.
  subject_prefix = (
    var.oidc_subject_format == "immutable"
    ? "repo:${local.repo.owner}@${local.repo.owner_id}/${local.repo.name}@${local.repo.id}"
    : "repo:${local.repo.owner}/${local.repo.name}"
  )

  # One user-assigned identity per role, each trusted only from the exact
  # GitHub contexts that need it. A job that declares an environment gets an
  # `environment:` subject instead of a `ref:` one, hence the mix.
  identities = {
    tf-plan = {
      purpose  = "Terraform plan on pull requests (read-only)"
      contexts = ["pull_request"]
    }
    tf-apply = {
      purpose  = "Terraform apply from main, in the infrastructure environment"
      contexts = ["environment:infrastructure"]
    }
    eval = {
      purpose  = "Evaluation: calls the model deployments, the safety evaluators and the assistant's API"
      contexts = ["pull_request", "ref:refs/heads/main"]
    }
    deploy = {
      purpose  = "Release from main: pushes images and updates the container app"
      contexts = ["ref:refs/heads/main", "environment:production"]
    }
  }

  credentials = merge([
    for role, identity in local.identities : {
      for context in identity.contexts :
      "${role}/${context}" => { role = role, subject = "${local.subject_prefix}:${context}" }
    }
  ]...)
}

resource "azurerm_user_assigned_identity" "ci" {
  for_each = local.identities

  name                = "id-${var.name}-${each.key}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
  tags                = merge(var.tags, { purpose = each.value.purpose })
}

resource "azurerm_federated_identity_credential" "github" {
  for_each = local.credentials

  # Names may hold letters, digits, dashes and underscores only.
  name                      = "github-${replace(replace(each.key, "/[^A-Za-z0-9-]/", "-"), "--", "-")}"
  user_assigned_identity_id = azurerm_user_assigned_identity.ci[each.value.role].id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = each.value.subject
}
