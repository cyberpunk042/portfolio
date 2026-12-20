# The repository's GitHub settings: the environments that gate every
# identity, the variables the workflows read, and the ruleset on main.
#
# They live in the bootstrap, applied by an administrator, because they ARE
# the access control: whoever could change an environment's branch policy or
# reviewers could become that environment's identity. No CI identity holds a
# GitHub token that can change them.
#
# Every value written is an identifier or an address, never a secret.

locals {
  # GitHub environment → the identity it unlocks, the Azure environment it
  # acts on, and who may use it.
  #   identity   null: the environment unlocks no identity (model-risk is an
  #              approval, nothing more)
  #   branch     "main": only runs from main; null: any branch (pull requests)
  #   reviewers  null: none; otherwise who approves each job, never the one
  #              who started the run
  github_environments = {
    infra-plan            = { identity = "tf-plan", target = null, branch = null, reviewers = null }
    infra-staging         = { identity = "tf-apply-staging", target = "staging", branch = "main", reviewers = null }
    infra-production      = { identity = "tf-apply-production", target = "production", branch = "main", reviewers = "production" }
    evaluation            = { identity = "ci-staging", target = "staging", branch = null, reviewers = null }
    staging               = { identity = "deploy-staging", target = "staging", branch = "main", reviewers = null }
    model-risk            = { identity = null, target = null, branch = "main", reviewers = "model_risk" }
    evaluation-production = { identity = "ci-production", target = "production", branch = "main", reviewers = null }
    production            = { identity = "deploy-production", target = "production", branch = "main", reviewers = "production" }
  }

  reviewer_groups = {
    production = var.production_reviewers
    model_risk = var.model_risk_reviewers
  }

  # What the pipeline reads about the Azure environment a job acts on. The
  # same names in every GitHub environment, so a job reads vars.GATEWAY_URL
  # and gets the right one for where it runs. AZURE_SUBSCRIPTION_ID is the
  # environment's own subscription: it exists only here, never as a
  # repository variable, so a job without an environment has none.
  target_variables = {
    for env in local.environments : env => {
      AZURE_SUBSCRIPTION_ID        = var.subscription_ids[env]
      RESOURCE_GROUP               = local.env[env].resource_group
      CONTAINER_APP_NAME           = local.env[env].app
      GATEWAY_URL                  = local.env[env].gateway_url
      SEARCH_ENDPOINT              = local.env[env].search_endpoint
      AZURE_AI_PROJECT_ENDPOINT    = local.env[env].project_endpoint
      API_SCOPE                    = "api://${azuread_application.api[env].client_id}/.default"
      RUNTIME_CLIENT_ID            = azurerm_user_assigned_identity.runtime[env].client_id
      TRACE_SAMPLE_RATE            = tostring(var.trace_sample_rate[env])
      LOG_ANALYTICS_WORKSPACE_NAME = local.env[env].logs
    }
  }

  environment_variables = merge([
    for name, ge in local.github_environments : merge(
      ge.identity == null ? {} : {
        "${name}/AZURE_CLIENT_ID" = { environment = name, name = "AZURE_CLIENT_ID", value = azurerm_user_assigned_identity.ci[ge.identity].client_id }
      },
      ge.target == null ? {} : {
        for key, value in local.target_variables[ge.target] :
        "${name}/${key}" => { environment = name, name = key, value = value }
      },
    )
  ]...)

  repository_variables = merge(
    {
      AZURE_TENANT_ID          = var.tenant_id
      AZURE_LOCATION           = var.location
      AZURE_NAME               = var.name
      AZURE_UNIQUE_SUFFIX      = var.unique_suffix
      TF_STATE_STORAGE         = azurerm_storage_account.state.name
      ACR_LOGIN_SERVER         = azurerm_container_registry.this.login_server
      CHAT_DEPLOYMENT          = module.names.deployments.chat
      EMBEDDING_DEPLOYMENT     = module.names.deployments.embedding
      JUDGE_DEPLOYMENT         = module.names.deployments.judge
      JUDGE_IS_REASONING_MODEL = tostring(var.judge_is_reasoning_model)
      # The registry's subscription (the release job's `az acr login`), and
      # each root's (the Terraform workflow, whose plan job has no target).
      SHARED_SUBSCRIPTION_ID     = var.subscription_ids.shared
      STAGING_SUBSCRIPTION_ID    = var.subscription_ids.staging
      PRODUCTION_SUBSCRIPTION_ID = var.subscription_ids.production
    },
    # Read by the Terraform roots (the container app's sign-in): tf-apply
    # cannot read Entra ID applications, so the bootstrap hands the IDs over.
    { for env in local.environments : "API_CLIENT_ID_${upper(env)}" => azuread_application.api[env].client_id },
  )
}

resource "github_repository_environment" "this" {
  for_each = local.github_environments

  repository  = local.repo.name
  environment = each.key

  # Not even an administrator skips the reviewers or the branch rule.
  can_admins_bypass   = false
  prevent_self_review = each.value.reviewers != null

  dynamic "reviewers" {
    for_each = each.value.reviewers == null ? [] : [local.reviewer_groups[each.value.reviewers]]
    content {
      users = reviewers.value.users
      teams = reviewers.value.teams
    }
  }

  dynamic "deployment_branch_policy" {
    for_each = each.value.branch == null ? [] : [each.value.branch]
    content {
      protected_branches     = false
      custom_branch_policies = true
    }
  }
}

resource "github_repository_environment_deployment_policy" "branch" {
  for_each = { for name, ge in local.github_environments : name => ge if ge.branch != null }

  repository     = local.repo.name
  environment    = github_repository_environment.this[each.key].environment
  branch_pattern = each.value.branch
}

resource "github_actions_environment_variable" "this" {
  for_each = local.environment_variables

  repository    = local.repo.name
  environment   = github_repository_environment.this[each.value.environment].environment
  variable_name = each.value.name
  value         = each.value.value
}

resource "github_actions_variable" "this" {
  for_each = local.repository_variables

  repository    = local.repo.name
  variable_name = each.key
  value         = each.value
}

# main changes only through a reviewed pull request whose gates passed, and
# that the owners of the changed paths approved: the pipeline's CODEOWNERS
# makes model risk an owner of the prompts, the thresholds, the datasets and
# the red-team plan, and the only owner of the holdout.
resource "github_repository_ruleset" "main" {
  repository  = local.repo.name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 1
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
      require_code_owner_review         = true
    }

    required_status_checks {
      strict_required_status_checks_policy = true

      dynamic "required_check" {
        for_each = var.required_checks
        content {
          context = required_check.value
          # GitHub Actions: only a check reported by Actions satisfies it.
          integration_id = 15368
        }
      }
    }
  }
}
