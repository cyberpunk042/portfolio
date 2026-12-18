# The organisation's GitHub guardrails, reviewed like code. Not secrets:
# replace the example values with your own. github_organization comes from
# the workflow (TF_VAR_* in .github/workflows/_root.yml).
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.

# gh api repos/OWNER/security-workflows --jq .id
required_workflow = {
  repository_id = 5000005 # EXAMPLE
  path          = ".github/workflows/security.yml"
}

# This repository: Terraform is not a CodeQL language, and bootstrap's
# ruleset (two reviews, a code owner, terraform-ok) governs it.
excluded_repositories = ["security-baseline"] # EXAMPLE
