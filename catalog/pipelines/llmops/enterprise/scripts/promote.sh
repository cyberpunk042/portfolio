#!/usr/bin/env bash
# Shift 100 % of the traffic to the tested candidate revision.
#
# The previous revision stays ACTIVE with no traffic (and its index stays in
# the search service), so a rollback is one command and needs no rebuild.
# Revisions older than that one are deactivated: their indexes are then
# free for prune_indexes.sh to delete.
#
# Environment: RESOURCE_GROUP CONTAINER_APP CURRENT CANDIDATE GITHUB_STEP_SUMMARY
set -euo pipefail

: "${RESOURCE_GROUP:?}" "${CONTAINER_APP:?}" "${CURRENT:?}" "${CANDIDATE:?}"

az containerapp ingress traffic set -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --revision-weight "${CANDIDATE}=100" "${CURRENT}=0" -o none
az containerapp revision label remove -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --label candidate -o none

mapfile -t older < <(az containerapp revision list -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --query "[?properties.active].name" -o tsv | grep -vxF -e "$CANDIDATE" -e "$CURRENT" || true)
for revision in "${older[@]}"; do
  az containerapp revision deactivate -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
    --revision "$revision" -o none
  echo "deactivated ${revision}"
done

{
  echo "### Released \`${CANDIDATE}\`"
  echo "The previous revision \`${CURRENT}\` stays active with no traffic, on its own index. To roll back:"
  echo '```bash'
  echo "az containerapp ingress traffic set -n ${CONTAINER_APP} -g ${RESOURCE_GROUP} --revision-weight ${CURRENT}=100 ${CANDIDATE}=0"
  echo '```'
} >> "$GITHUB_STEP_SUMMARY"
