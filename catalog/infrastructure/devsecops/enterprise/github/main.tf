# The organisation's GitHub guardrails: what every repository's workflows may
# run, what their token may do, and what every default branch requires. The
# per-repository settings of DevSecOps · Scale-up, made organisation-wide.
#
# Not here, and why:
#   - GitHub Code Security and secret scanning are enabled by the
#     organisation's security configuration (README §6.2): the provider has
#     no resource for it. The code-scanning rule below fails closed if CodeQL
#     results are missing, so a repository without them cannot merge.
#   - Each repository's own ruleset (approvals, its CI checks) belongs to its
#     team. Rulesets layer: GitHub enforces the union, so this one adds the
#     organisation's floor without owning the rest.

# Only GitHub's actions and the listed ones, each pinned to a commit SHA: a
# moved tag cannot change what runs.
resource "github_actions_organization_permissions" "this" {
  enabled_repositories = "all"
  allowed_actions      = "selected"
  sha_pinning_required = true

  allowed_actions_config {
    github_owned_allowed = true
    verified_allowed     = false
    patterns_allowed     = sort(var.allowed_action_patterns)
  }
}

# GITHUB_TOKEN is read-only unless a workflow asks for more, job by job, and
# a workflow can never approve a pull request (a bot approving its own
# change would satisfy the review rule).
resource "github_actions_organization_workflow_permissions" "this" {
  organization_slug                = var.github_organization
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

resource "github_organization_ruleset" "security_baseline" {
  name        = "security-baseline"
  target      = "branch"
  enforcement = "active"

  # No bypass actors: an organisation owner merging past the floor is what
  # this ruleset exists to prevent.

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
    repository_name {
      include = ["~ALL"]
      exclude = var.excluded_repositories
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    # One reviewer who did not push last; teams raise it in their own
    # ruleset.
    pull_request {
      required_approving_review_count   = 1
      dismiss_stale_reviews_on_push     = true
      require_last_push_approval        = true
      required_review_thread_resolution = true
    }

    # The organisation's security workflow runs on every pull request, from
    # the central repository, whatever the repository's own workflows do.
    # Creating a repository or a branch has no pull request for it to run on;
    # without do_not_enforce_on_create, GitHub refuses the creation itself
    # (GitHub Docs, "Troubleshooting rules", Blocking repository creation).
    # Merges into the default branch still need the workflow to pass.
    required_workflows {
      do_not_enforce_on_create = true

      required_workflow {
        repository_id = var.required_workflow.repository_id
        path          = var.required_workflow.path
        ref           = var.required_workflow.ref
      }
    }

    required_code_scanning {
      required_code_scanning_tool {
        tool                      = var.code_scanning.tool
        security_alerts_threshold = var.code_scanning.security_alerts_threshold
        alerts_threshold          = var.code_scanning.alerts_threshold
      }
    }
  }
}
