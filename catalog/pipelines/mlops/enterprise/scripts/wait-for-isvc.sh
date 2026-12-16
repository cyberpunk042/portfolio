#!/usr/bin/env bash
# Wait until an InferenceService serves a given image digest and is Ready.
#
#   scripts/wait-for-isvc.sh NAMESPACE NAME DIGEST [TIMEOUT_SECONDS]
#
# Argo CD applies Git asynchronously, so "committed" is not "running". Ready
# means all of:
#   - the live spec carries the digest (Argo CD has synced the commit);
#   - metadata.generation was observed by the controller;
#   - the newest predictor revision is also the newest *ready* revision;
#   - the Ready condition is True.
# Prints the in-cluster URL on success; exits 1 on timeout with the last status.
set -euo pipefail

namespace="${1:?usage: wait-for-isvc.sh NAMESPACE NAME DIGEST [TIMEOUT_SECONDS]}"
name="${2:?}"
digest="${3:?}"
timeout="${4:-900}"
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "invalid digest: ${digest}" >&2; exit 2; }

deadline=$((SECONDS + timeout))
isvc='{}'
while :; do
  if live="$(kubectl get inferenceservice "$name" -n "$namespace" -o json 2>/dev/null)"; then
    isvc="$live"
  fi
  if jq -e --arg digest "$digest" '
      ((.spec.predictor.containers[0].image // "") | endswith("@" + $digest))
      and (.status.observedGeneration == .metadata.generation)
      and (.status.components.predictor.latestReadyRevision
           == .status.components.predictor.latestCreatedRevision)
      and ([.status.conditions[]? | select(.type == "Ready" and .status == "True")] | length == 1)
    ' <<<"$isvc" >/dev/null; then
    jq -r '.status.address.url' <<<"$isvc"
    exit 0
  fi
  if ((SECONDS >= deadline)); then
    echo "::error title=rollout::${namespace}/${name} not ready with ${digest} after ${timeout}s" >&2
    jq '{image: .spec.predictor.containers[0].image, conditions: .status.conditions}' <<<"$isvc" >&2
    exit 1
  fi
  sleep "${WAIT_INTERVAL_SECONDS:-15}"
done
