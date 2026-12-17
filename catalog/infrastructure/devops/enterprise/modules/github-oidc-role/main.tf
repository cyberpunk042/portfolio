# An IAM role that GitHub Actions assumes through OIDC, for exact subjects of
# one repository only.
#
# GitHub's `sub` claim comes in two formats (docs: "Immutable subject claims"):
#   legacy     repo:OWNER/REPO:<context>
#   immutable  repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>   (repositories
#              created after 2026-07-15, and any that opt in)
# AWS can only test `sub` and `aud` for GitHub, so the format is an explicit
# input: a trust policy written for the wrong one rejects every token.
locals {
  repo = var.repository
  subject_prefix = (
    var.subject_format == "immutable"
    ? "repo:${local.repo.owner}@${local.repo.owner_id}/${local.repo.name}@${local.repo.id}"
    : "repo:${local.repo.owner}/${local.repo.name}"
  )
  subjects = [for context in var.subject_contexts : "${local.subject_prefix}:${context}"]
}

locals {
  # Built with jsonencode rather than a policy-document data source so the
  # exact document AWS receives can be asserted in tests.
  trust_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "GitHubActionsOIDC"
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = var.oidc_provider_arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Exact subjects, no wildcards: a new branch or environment never
          # inherits access by accident.
          "token.actions.githubusercontent.com:sub" = local.subjects
        }
      }
    }]
  })
}

resource "aws_iam_role" "this" {
  #checkov:skip=CKV_AWS_393:False positive on GitHub's immutable subject format (repo:OWNER@ID/REPO@ID:...), which Checkov 3.4.15 does not parse. Subjects are exact, without wildcards (validated, tested).
  name                 = var.name
  path                 = var.path
  description          = var.description
  assume_role_policy   = local.trust_policy
  permissions_boundary = var.permissions_boundary_arn
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "inline" {
  count = var.policy_json == null ? 0 : 1

  name   = "${var.name}-permissions"
  role   = aws_iam_role.this.id
  policy = var.policy_json
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset(var.managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}
