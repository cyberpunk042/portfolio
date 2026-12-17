# Application main: changes land through the merge queue, which re-runs CI
# on the exact commit that will land (main + the queued pull requests), and
# only once a code owner of every changed path has approved.
resource "github_repository_ruleset" "app_main" {
  repository  = var.app_repository.name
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
      require_code_owner_review         = true
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    merge_queue {
      merge_method                      = "SQUASH"
      grouping_strategy                 = "ALLGREEN"
      max_entries_to_build              = 5
      min_entries_to_merge              = 1
      max_entries_to_merge              = 5
      min_entries_to_merge_wait_minutes = 5
      check_response_timeout_minutes    = 60
    }

    required_status_checks {
      # The queue tests the merged result; requiring an up-to-date branch as
      # well would only make authors rebase for nothing.
      strict_required_status_checks_policy = false

      required_check {
        context        = var.required_check
        integration_id = 15368 # GitHub Actions
      }
    }
  }
}

# GitOps main: what Argo CD deploys. Only the pipeline's App pushes to it
# directly (release.yml for staging, promote.yml for production, both
# recorded in GitHub deployments); people change it through reviewed pull
# requests, including a revert to roll back.
resource "github_repository_ruleset" "gitops_main" {
  repository  = var.gitops_repository.name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  bypass_actors {
    actor_type  = "Integration"
    actor_id    = var.gitops_app.app_id
    bypass_mode = "always"
  }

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
      require_code_owner_review         = true
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }
  }
}
