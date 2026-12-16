#!/usr/bin/env bash
# Print, as a compact JSON array, the services affected between two commits.
#
#   scripts/affected-services.sh BASE_SHA HEAD_SHA
#
# A service is a directory services/<name>/ that contains a package.json.
# It is affected when a file under it changed. Every service is affected when
# a SHARED path changed (libraries, tooling, CI definitions) or when BASE is
# unknown (first push of a branch, force-push, shallow history).
#
# Event → arguments used by the workflows:
#   pull_request   base.sha            github.sha (the merge commit)
#   merge_group    merge_group.base_sha  merge_group.head_sha
#   push           event.before        github.sha
set -euo pipefail

base="${1:?usage: affected-services.sh BASE_SHA HEAD_SHA}"
head="${2:?usage: affected-services.sh BASE_SHA HEAD_SHA}"

# Changes here rebuild everything. Keep this list short and deliberate.
shared_paths=(
  "libs/"
  "tooling/"
  ".github/workflows/"
  ".nvmrc"
)

mapfile -t all_services < <(
  find services -mindepth 2 -maxdepth 2 -name package.json -printf '%h\n' 2>/dev/null \
    | sed 's#^services/##' | sort
)

emit() { printf '%s\n' "$@" | sed '/^$/d' | jq -R . | jq -cs .; }

if ((${#all_services[@]} == 0)); then
  echo "[]"
  exit 0
fi

if [[ "$base" =~ ^0+$ ]] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "affected-services: base ${base} unavailable, selecting all services" >&2
  emit "${all_services[@]}"
  exit 0
fi

mapfile -t changed < <(git diff --name-only "$base" "$head")

for file in "${changed[@]}"; do
  for shared in "${shared_paths[@]}"; do
    if [[ "$file" == "$shared"* ]]; then
      echo "affected-services: shared path ${file} changed, selecting all services" >&2
      emit "${all_services[@]}"
      exit 0
    fi
  done
done

affected=()
for service in "${all_services[@]}"; do
  for file in "${changed[@]}"; do
    if [[ "$file" == "services/${service}/"* ]]; then
      affected+=("$service")
      break
    fi
  done
done

emit "${affected[@]+"${affected[@]}"}"
