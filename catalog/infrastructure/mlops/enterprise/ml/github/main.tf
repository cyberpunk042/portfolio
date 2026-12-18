# -----------------------------------------------------------------------------
# The ML repository's settings: variables, environments, the ruleset on main
# and the organisation runner groups its self-hosted jobs run in.
# -----------------------------------------------------------------------------
resource "github_actions_variable" "ml" {
  for_each = local.ml_variables

  repository    = var.ml_repository.name
  variable_name = each.key
  value         = each.value
}

# staging and production: deployment records of GitOps commits, main only.
# model-risk-review: the model risk team approves, never the author.
locals {
  environments = {
    staging           = { reviewers = null }
    model-risk-review = { reviewers = var.model_risk_reviewers }
    production        = { reviewers = null }
  }
}

resource "github_repository_environment" "ml" {
  for_each = local.environments

  repository          = var.ml_repository.name
  environment         = each.key
  can_admins_bypass   = false
  prevent_self_review = each.value.reviewers != null

  dynamic "reviewers" {
    for_each = each.value.reviewers == null ? [] : [each.value.reviewers]
    content {
      teams = reviewers.value.teams
      users = reviewers.value.users
    }
  }

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "ml_main" {
  for_each = local.environments

  repository     = var.ml_repository.name
  environment    = github_repository_environment.ml[each.key].environment
  branch_pattern = "main"
}

resource "github_repository_ruleset" "main" {
  repository  = var.ml_repository.name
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

    # Code owners: model risk on thresholds, fairness and the skops
    # allow-list, SRE on canary criteria (the ML repository's CODEOWNERS).
    pull_request {
      required_approving_review_count   = 1
      require_code_owner_review         = true
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    # The model gates are required checks: a challenger that loses to the
    # champion, or fails fairness, cannot merge.
    required_status_checks {
      strict_required_status_checks_policy = true

      dynamic "required_check" {
        for_each = var.required_checks
        content {
          context        = required_check.value
          integration_id = 15368 # GitHub Actions
        }
      }
    }
  }
}

# -----------------------------------------------------------------------------
# Runner groups. Each is visible to the ML repository only, never to a public
# repository; the scale sets in the clusters register into them.
#
#   ml-training  GPU runners that run pull-request code (reproduce) and
#                training on main. Not restricted to workflows: GitHub
#                documents pinning a non-reusable workflow to a branch, and a
#                pull_request run's ref is refs/pull/N/merge; besides, a pull
#                request can edit the workflow file it runs. The defences are
#                elsewhere: same-repository PRs only, ephemeral Pods, no cloud
#                identity, a cluster in its own project.
#   ml-deploy    runners inside the serving cluster, which can read the
#                InferenceServices: only ml-release.yml and ml-canary.yml as
#                they are on main may use them.
# -----------------------------------------------------------------------------
resource "github_actions_runner_group" "ml_training" {
  name                       = "ml-training"
  visibility                 = "selected"
  selected_repository_ids    = [var.ml_repository.id]
  allows_public_repositories = false
  restricted_to_workflows    = false # see above
}

resource "github_actions_runner_group" "ml_deploy" {
  name                       = "ml-deploy"
  visibility                 = "selected"
  selected_repository_ids    = [var.ml_repository.id]
  allows_public_repositories = false

  restricted_to_workflows = true
  selected_workflows      = values(local.main_workflow)
}
