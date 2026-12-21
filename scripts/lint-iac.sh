#!/usr/bin/env bash
# Check every Terraform example in catalog/infrastructure/<discipline>/<tier>/.
#
#   PATH="$(scripts/install-iac-tools.sh):$PATH" scripts/lint-iac.sh [EXAMPLE_DIR ...]
#
# Per example:
#   terraform fmt       formatting, recursively
#   terraform validate  every root (a directory with .terraform.lock.hcl) and
#                       every module with tests, against the locked providers
#   terraform test      every directory with tests/*.tftest.hcl; mock
#                       providers, so no cloud account or credentials
#   TFLint              with each .tflint.hcl found in the example
#   Trivy config        misconfigurations; exceptions are inline and justified.
#                       Scanned with the TF_VAR_* values in
#                       scripts/lint-iac-vars/<discipline>/<tier>.env, so it
#                       sees what the example's own workflow sees: some checks
#                       only fire once a variable resolves a name (the trail's
#                       bucket, for example). The file must name exactly the
#                       TF_VAR_* that the example's workflows set.
#   Checkov             when the example's own workflow runs it (CHECKOV_IMAGE):
#                       that pinned image through Docker, else `checkov` on PATH
#   conftest verify     unit tests of the example's Rego policies, if any
#
# The workflows inside each example are linted by scripts/lint-catalog.sh.
set -euo pipefail

export CHECKPOINT_DISABLE=1 TF_IN_AUTOMATION=1 TF_INPUT=0

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

for tool in terraform tflint trivy conftest; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done
# Rulesets installed by install-iac-tools.sh live next to the binaries.
if [[ -z "${TFLINT_PLUGIN_DIR:-}" ]]; then
  export TFLINT_PLUGIN_DIR
  TFLINT_PLUGIN_DIR="$(dirname "$(command -v tflint)")/tflint-plugins"
fi

if (($# > 0)); then
  examples=("$@")
else
  mapfile -t examples < <(find catalog/infrastructure -mindepth 2 -maxdepth 2 -type d | sort)
fi

failed=()
for example in "${examples[@]}"; do
  example="${example%/}"
  name="${example#catalog/infrastructure/}"
  echo "::group::${name}"
  ok=true

  terraform fmt -check -recursive -diff "$example" || ok=false

  # Roots are the directories with a dependency lock file; modules with tests
  # are initialised the same way (a module has no lock file of its own).
  mapfile -t dirs < <(
    {
      find "$example" -name .terraform.lock.hcl -not -path '*/.terraform/*' -printf '%h\n'
      find "$example" -path '*/tests/*.tftest.hcl' -not -path '*/.terraform/*' -printf '%h\n' | xargs -r -n1 dirname
    } | sort -u
  )
  for dir in "${dirs[@]}"; do
    echo "--- ${dir}"
    lock=()
    [[ -f "${dir}/.terraform.lock.hcl" ]] && lock=(-lockfile=readonly)
    if terraform -chdir="$dir" init -backend=false "${lock[@]}" -no-color >/dev/null; then
      terraform -chdir="$dir" validate -no-color || ok=false
      if compgen -G "${dir}/tests/*.tftest.hcl" >/dev/null; then
        terraform -chdir="$dir" test -no-color || ok=false
      fi
    else
      terraform -chdir="$dir" init -backend=false "${lock[@]}" -no-color || true
      ok=false
    fi
  done

  while IFS= read -r config; do
    (cd "$(dirname "$config")" && tflint --recursive --config "$PWD/.tflint.hcl" --format compact) || ok=false
  done < <(find "$example" -name .tflint.hcl -not -path '*/.terraform/*')

  # Representative values for the variables the example's workflows set,
  # checked against those workflows so the two cannot drift apart.
  scan_env=()
  vars_file="scripts/lint-iac-vars/${name}.env"
  workflow_vars="$(grep -rhoE '^[[:space:]]+TF_VAR_[A-Za-z0-9_]+:' "$example/.github/workflows" 2>/dev/null | tr -d ' :' | sort -u || true)"
  if [[ -f "$vars_file" ]]; then
    mapfile -t scan_env < <(grep -vE '^[[:space:]]*(#|$)' "$vars_file")
  fi
  fixture_vars="$(printf '%s\n' "${scan_env[@]}" | sed -n 's/^\(TF_VAR_[A-Za-z0-9_]*\)=.*/\1/p' | sort -u)"
  if [[ "$workflow_vars" != "$fixture_vars" ]]; then
    echo "error: ${vars_file} must set exactly the TF_VAR_* of ${example}/.github/workflows:" >&2
    diff <(echo "$workflow_vars") <(echo "$fixture_vars") --label workflows --label "$vars_file" -u >&2 || true
    ok=false
  fi
  env "${scan_env[@]}" trivy config --quiet --skip-version-check --exit-code 1 \
    --skip-dirs '**/.terraform' "$example" || ok=false

  # The same image, by digest, as the example's workflow. Without Docker
  # (local runs), a `checkov` of the same version on PATH.
  checkov_image="$(grep -rhoE 'CHECKOV_IMAGE: "[^"]+"' "$example/.github/workflows" 2>/dev/null | sed -n '1s/.*: "\(.*\)"/\1/p' || true)"
  if [[ -n "$checkov_image" ]]; then
    checkov_args=(--directory . --framework terraform --skip-path '\.terraform' --skip-download --quiet --compact)
    if docker info >/dev/null 2>&1; then
      docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/$example:/repo" -w /repo \
        "$checkov_image" "${checkov_args[@]}" || ok=false
    elif command -v checkov >/dev/null; then
      want="${checkov_image#*:}" && want="${want%@*}"
      [[ "$(checkov --version)" == "$want" ]] || echo "warning: checkov $(checkov --version) on PATH, the example pins ${want}" >&2
      (cd "$example" && checkov "${checkov_args[@]}") || ok=false
    else
      echo "missing tool: docker or checkov (required by ${name})" >&2
      ok=false
    fi
  fi

  while IFS= read -r policy_dir; do
    conftest verify --no-color --policy "$policy_dir" || ok=false
  done < <(find "$example" -name '*_test.rego' -not -path '*/.terraform/*' -printf '%h\n' | sort -u)

  echo "::endgroup::"
  if [[ "$ok" == true ]]; then
    echo "PASS ${name}"
  else
    echo "FAIL ${name}"
    failed+=("$name")
  fi
done

if ((${#failed[@]} > 0)); then
  echo "IaC checks failed: ${failed[*]}" >&2
  exit 1
fi
echo "IaC checks passed (${#examples[@]} examples)."
