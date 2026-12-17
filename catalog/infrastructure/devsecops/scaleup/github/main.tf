# The application repository's security settings: what the DevSecOps ·
# Scale-up pipeline's "One-time setup" asks for, as code.
#
# Not here, and why:
#   - GitHub Code Security and secret scanning are enabled by the
#     organisation's security configuration (README §6.2). The provider can
#     only set them through github_repository, which would adopt and reset
#     every other repository setting; the code-scanning rule below fails
#     closed if CodeQL results are missing, so turning it off blocks merges
#     instead of passing them.
#   - The `main` ruleset of DevOps · Scale-up (pull request, approvals,
#     `ci` checks) belongs to that stack. Rulesets layer: GitHub enforces the
#     union of both, so this one adds the security requirements without
#     owning the rest.

resource "github_repository_vulnerability_alerts" "app" {
  repository = var.app_repository.name
}

# Security update pull requests need alerts first.
resource "github_repository_dependabot_security_updates" "app" {
  repository = var.app_repository.name
  enabled    = true

  depends_on = [github_repository_vulnerability_alerts.app]
}

resource "github_repository_ruleset" "security" {
  repository  = var.app_repository.name
  name        = "security"
  target      = "branch"
  enforcement = "active"

  # No bypass actors: an administrator merging past the security gate is
  # exactly what this ruleset exists to prevent.

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    required_status_checks {
      # Freshness is the main ruleset's choice (DevOps · Scale-up).
      strict_required_status_checks_policy = false

      dynamic "required_check" {
        for_each = var.required_checks
        content {
          context = required_check.value
          # GitHub Actions: only a check reported by Actions satisfies it.
          integration_id = 15368
        }
      }
    }

    # The merge waits for the tool's results on the pull request and is
    # blocked by new alerts at or above the thresholds.
    required_code_scanning {
      required_code_scanning_tool {
        tool                      = var.code_scanning.tool
        security_alerts_threshold = var.code_scanning.security_alerts_threshold
        alerts_threshold          = var.code_scanning.alerts_threshold
      }
    }
  }
}
