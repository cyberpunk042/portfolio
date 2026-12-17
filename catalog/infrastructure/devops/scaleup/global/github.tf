# Repository-level settings of the application repository: the variables
# its workflows read, and the ruleset that guards main. Per-environment
# settings (staging, production) live with each environment's platform.
resource "github_actions_variable" "app" {
  for_each = {
    AWS_REGION         = var.region
    AWS_BUILD_ROLE_ARN = module.build_role.arn
    ECR_REGISTRY       = split("/", aws_ecr_repository.app.repository_url)[0]
    ECR_REPOSITORY     = aws_ecr_repository.app.name
  }

  repository    = var.app_repository.name
  variable_name = each.key
  value         = each.value
}

resource "github_repository_ruleset" "main" {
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
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    required_status_checks {
      strict_required_status_checks_policy = true

      required_check {
        context = var.required_check
        # GitHub Actions: only a check reported by Actions satisfies it.
        integration_id = 15368
      }
    }
  }
}
