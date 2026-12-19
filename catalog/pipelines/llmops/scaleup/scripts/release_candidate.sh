#!/usr/bin/env bash
# Create a candidate revision of the assistant with NO traffic.
#
#   1. Give the revision serving users today an explicit 100 % of the
#      traffic, so the new revision starts with none.
#   2. Create the new revision from the image DIGEST, with every setting of
#      the revision, the search index included. A revision is immutable:
#      image + index + settings are deployed, promoted and rolled back
#      together. After the first Terraform apply, this script owns the
#      container's image and environment (infrastructure README §3.8).
#   3. Label it "candidate": it answers on its own URL,
#      https://<app>---candidate.<environment domain>, for the canary.
#
# Environment: RESOURCE_GROUP CONTAINER_APP IMAGE DIGEST INDEX
#              GATEWAY_URL SEARCH_ENDPOINT CHAT_DEPLOYMENT EMBEDDING_DEPLOYMENT
#              RUNTIME_CLIENT_ID TRACE_SAMPLE_RATE GITHUB_RUN_NUMBER
#              GITHUB_RUN_ATTEMPT GITHUB_OUTPUT
set -euo pipefail

: "${DIGEST:?}" "${INDEX:?}" "${IMAGE:?}" "${RESOURCE_GROUP:?}" "${CONTAINER_APP:?}"
[[ "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "::error title=release::not an image digest: ${DIGEST}"; exit 1; }
[[ "$INDEX" =~ ^[a-z][a-z0-9-]+-[0-9a-f]{12}$ ]] || { echo "::error title=release::not an index name: ${INDEX}"; exit 1; }

app=$(az containerapp show -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" -o json)
current=$(jq -r '
  [.properties.configuration.ingress.traffic[] | select(.weight == 100)][0]
  | if .revisionName then .revisionName
    elif .latestRevision then "LATEST" else empty end' <<<"$app")
[[ "$current" == "LATEST" ]] && current=$(jq -r '.properties.latestRevisionName' <<<"$app")
[[ -n "$current" ]] || { echo "::error title=release::no revision has 100 % of the traffic"; exit 1; }
az containerapp ingress traffic set -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --revision-weight "${current}=100" -o none

suffix="run-${GITHUB_RUN_NUMBER}-${GITHUB_RUN_ATTEMPT}"
az containerapp update -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --image "${IMAGE}@${DIGEST}" --revision-suffix "$suffix" \
  --replace-env-vars \
    "SEARCH_INDEX=${INDEX}" \
    "GATEWAY_URL=${GATEWAY_URL:?}" \
    "SEARCH_ENDPOINT=${SEARCH_ENDPOINT:?}" \
    "CHAT_DEPLOYMENT=${CHAT_DEPLOYMENT:?}" \
    "EMBEDDING_DEPLOYMENT=${EMBEDDING_DEPLOYMENT:?}" \
    "AZURE_CLIENT_ID=${RUNTIME_CLIENT_ID:?}" \
    "AZURE_TOKEN_CREDENTIALS=ManagedIdentityCredential" \
    "TRACE_SAMPLE_RATE=${TRACE_SAMPLE_RATE:?}" \
  -o none

name="${CONTAINER_APP}--${suffix}"
az containerapp revision label add -n "$CONTAINER_APP" -g "$RESOURCE_GROUP" \
  --revision "$name" --label candidate --yes -o none

fqdn=$(jq -r '.properties.configuration.ingress.fqdn' <<<"$app")
domain="${fqdn#*.}"
{
  echo "current=${current}"
  echo "candidate=${name}"
  echo "url=https://${CONTAINER_APP}---candidate.${domain}"
} >> "$GITHUB_OUTPUT"
echo "candidate ${name} on ${INDEX}, no traffic; ${current} keeps 100 %"
