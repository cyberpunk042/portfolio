#!/usr/bin/env bash
# Lint the workflows of every example in catalog/pipelines/<discipline>/<tier>/
# and catalog/infrastructure/<discipline>/<tier>/.
#
#   scripts/lint-catalog.sh [EXAMPLE_DIR ...]     (default: all examples)
#
# Each example is copied into its own throw-away git repository before
# linting. This matters: actionlint resolves local reusable workflows
# ("uses: ./.github/workflows/x.yml") relative to the repository root, and
# when it is run from this repository on nested paths it cannot see those
# files and silently skips checking the calls (inputs, secrets, outputs).
#
# Per example:
#   actionlint   workflow syntax, expressions, reusable-workflow contracts,
#                and shellcheck on every `run:` block (shellcheck on PATH)
#   ShellCheck   every *.sh file
#   zizmor       GitHub Actions security audit (offline, no API calls)
#
# Tools are taken from PATH. CI installs pinned, checksum-verified versions.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

for tool in actionlint shellcheck zizmor git; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done

if (($# > 0)); then
  examples=("$@")
else
  mapfile -t examples < <(find catalog/pipelines catalog/infrastructure -mindepth 2 -maxdepth 2 -type d | sort)
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failed=()
for example in "${examples[@]}"; do
  example="${example%/}"
  name="${example#catalog/}"
  echo "::group::${name}"
  dest="${work}/${name//\//-}"
  mkdir -p "$dest"
  cp -R "${example}/." "$dest/"
  git -C "$dest" init --quiet
  git -C "$dest" add --all

  ok=true
  (cd "$dest" && actionlint) || ok=false

  mapfile -t scripts < <(cd "$dest" && git ls-files '*.sh')
  if ((${#scripts[@]} > 0)); then
    (cd "$dest" && shellcheck --severity=style "${scripts[@]}") || ok=false
  fi

  # --offline: no GitHub API calls, deterministic in CI and locally.
  (cd "$dest" && zizmor --offline --min-severity=low --no-progress \
    --config "${repo_root}/scripts/zizmor.yml" .) || ok=false

  echo "::endgroup::"
  if [[ "$ok" == true ]]; then
    echo "PASS ${name}"
  else
    echo "FAIL ${name}"
    failed+=("$name")
  fi
done

if ((${#failed[@]} > 0)); then
  echo "Catalogue lint failed: ${failed[*]}" >&2
  exit 1
fi
echo "Catalogue lint passed (${#examples[@]} examples)."
