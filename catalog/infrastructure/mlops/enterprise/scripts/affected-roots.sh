#!/usr/bin/env bash
# Print, as a compact JSON array, the Terraform roots affected between two
# commits, each as {"id", "root", "scope"}:
#
#   scripts/affected-roots.sh BASE_SHA HEAD_SHA
#   scripts/affected-roots.sh --all
#
# A root is affected when a file under it changed (its terraform.tfvars
# included) or when a module it uses, directly or through another module,
# changed. Every root is affected when the workflows, the policies or the
# scripts changed, or when BASE is unknown (first push, force-push, shallow
# history): a change to how plans run is tested by running them.
#
# bootstrap/ is never listed: CI checks and tests it, an administrator
# applies it (README §6.1).
set -euo pipefail

# id                root               scope: environment infra-<scope>
roots=(
  "ml-platform       ml/platform        ml"
  "ml-github         ml/github          ml"
  "training-cluster  training/cluster   training"
  "training-runners  training/runners   training"
  "serving-cluster   serving/cluster    serving"
  "serving-platform  serving/platform   serving"
)

everything_paths=(
  ".github/workflows/"
  "policy/"
  "scripts/"
)

emit() {
  local line id root scope
  for line in "$@"; do
    read -r id root scope <<<"$line"
    jq -cn --arg id "$id" --arg root "$root" --arg scope "$scope" \
      '{id: $id, root: $root, scope: $scope}'
  done | jq -cs .
}

# Module directories a directory uses, transitively: every local
# `source = "./…"` or `source = "../…"` in its .tf files.
modules_of() {
  local dir="$1" src mod
  while IFS= read -r src; do
    mod="$(realpath -m --relative-to=. "${dir}/${src}")"
    if [[ -z "${seen[$mod]:-}" ]]; then
      seen[$mod]=1
      echo "$mod"
      modules_of "$mod"
    fi
  done < <(grep -hoE '^\s*source\s*=\s*"\.\.?/[^"]+"' "$dir"/*.tf 2>/dev/null | sed -E 's/.*"(.*)"/\1/')
}

if [[ "${1:-}" == "--all" ]]; then
  emit "${roots[@]}"
  exit 0
fi

base="${1:?usage: affected-roots.sh BASE_SHA HEAD_SHA | --all}"
head="${2:?usage: affected-roots.sh BASE_SHA HEAD_SHA | --all}"

if [[ "$base" =~ ^0+$ ]] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "affected-roots: base ${base} unavailable, selecting all roots" >&2
  emit "${roots[@]}"
  exit 0
fi

# Paths relative to this directory, so the script works at the top of the
# infrastructure repository and in a subdirectory of a larger one.
mapfile -t changed < <(git diff --name-only --relative "$base" "$head")

for file in "${changed[@]}"; do
  for path in "${everything_paths[@]}"; do
    if [[ "$file" == "$path"* ]]; then
      echo "affected-roots: ${file} changed, selecting all roots" >&2
      emit "${roots[@]}"
      exit 0
    fi
  done
done

affected=()
for line in "${roots[@]}"; do
  read -r _ root _ <<<"$line"
  declare -A seen=()
  mapfile -t deps < <(modules_of "$root")
  unset seen
  for file in "${changed[@]}"; do
    hit=false
    [[ "$file" == "$root/"* ]] && hit=true
    for dep in "${deps[@]+"${deps[@]}"}"; do
      [[ "$file" == "$dep/"* ]] && hit=true
    done
    if [[ "$hit" == true ]]; then
      affected+=("$line")
      break
    fi
  done
done

emit "${affected[@]+"${affected[@]}"}"
