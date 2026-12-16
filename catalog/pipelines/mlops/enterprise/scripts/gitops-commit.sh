#!/usr/bin/env bash
# Apply one scripts/gitops-model.sh change to a checked-out GitOps repository,
# commit it as the GitHub App, and push (rebasing on concurrent pushes).
#
#   scripts/gitops-commit.sh GITOPS_DIR SUBJECT <gitops-model.sh arguments after GITOPS_DIR...>
#   e.g. scripts/gitops-commit.sh gitops "production: canary 100 %" traffic production 100
#
# Environment: GH_TOKEN (App installation token), APP_SLUG, RUN_URL, GITHUB_SHA.
# Git asks gh for credentials (`gh auth setup-git`), so the token is never
# written to .git/config. Idempotent: no change → no commit, exit 0.
set -euo pipefail

gitops_dir="${1:?usage: gitops-commit.sh GITOPS_DIR SUBJECT MODE ENV ...}"
subject="${2:?}"
mode="${3:?}"
shift 3
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

gh auth setup-git
user_id="$(gh api "/users/${APP_SLUG:?}%5Bbot%5D" --jq .id)"
git -C "$gitops_dir" config user.name "${APP_SLUG}[bot]"
git -C "$gitops_dir" config user.email "${user_id}+${APP_SLUG}[bot]@users.noreply.github.com"

change="$("${script_dir}/gitops-model.sh" "$mode" "$gitops_dir" "$@")"

git -C "$gitops_dir" add apps/churn
if git -C "$gitops_dir" diff --cached --quiet; then
  echo "GitOps repository already says this; nothing to commit."
  exit 0
fi
git -C "$gitops_dir" commit --quiet --file - <<MSG
${subject}

${change}

Source-Commit: ${GITHUB_SHA:?}
Pipeline-Run: ${RUN_URL:?}
MSG
for attempt in 1 2 3; do
  if git -C "$gitops_dir" push origin HEAD:main; then break; fi
  [[ $attempt == 3 ]] && exit 1
  git -C "$gitops_dir" pull --rebase origin main
done
{ echo "### GitOps"; echo; echo "- ${change}"; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
