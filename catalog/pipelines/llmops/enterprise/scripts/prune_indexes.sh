#!/usr/bin/env bash
# Delete the search indexes no active revision uses.
#
# Kept: the index named in SEARCH_INDEX of every ACTIVE revision of the app
# (the one serving users, the candidate, and the previous one kept for
# rollback), and EXPECTED_INDEX. Deleted: every other index of the prefix,
# typically built by pull requests or replaced by a newer one. A pull request
# running at that moment may lose its index: its evaluation then fails (the
# gate fails closed) and a re-run builds it again.
#
# Environment: RESOURCE_GROUP CONTAINER_APP EXPECTED_INDEX SEARCH_ENDPOINT
set -euo pipefail

: "${RESOURCE_GROUP:?}" "${CONTAINER_APP:?}" "${EXPECTED_INDEX:?}"

mapfile -t used < <(az containerapp revision list -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --query "[?properties.active].properties.template.containers[0].env[?name=='SEARCH_INDEX'].value[]" \
  -o tsv)

keep=(--keep "$EXPECTED_INDEX")
for index in "${used[@]}"; do
  [[ -n "$index" ]] && keep+=(--keep "$index")
done
uv run --locked python -m assistant.indexer prune "${keep[@]}"
