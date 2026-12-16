#!/usr/bin/env bash
# Change what the GitOps repository says about the churn model in one environment.
#
#   scripts/gitops-model.sh release GITOPS_DIR ENV IMAGE_REPOSITORY DIGEST MODEL_VERSION [CANARY_PERCENT]
#       Pin the image digest and model version. With CANARY_PERCENT (1-99),
#       KServe sends that share of traffic to the new revision and the rest to
#       the last rolled-out one. Without it, the new revision gets 100 %.
#   scripts/gitops-model.sh traffic GITOPS_DIR ENV PERCENT
#       Change only the canary share: 100 promotes, 0 sends everything back to
#       the previous revision (rollback), anything between widens the canary.
#
# Owns apps/churn/overlays/ENV/{kustomization.yaml images, rollout.yaml};
# renders the overlay afterwards to prove it still builds. Prints a one-line
# description of the change on stdout, for the commit message.
set -euo pipefail

mode="${1:?usage: gitops-model.sh release|traffic GITOPS_DIR ENV ...}"
gitops_dir="${2:?}"
environment="${3:?}"
[[ "$environment" =~ ^(staging|production)$ ]] || { echo "invalid environment: ${environment}" >&2; exit 2; }
overlay="${gitops_dir}/apps/churn/overlays/${environment}"
[[ -f "${overlay}/kustomization.yaml" ]] || { echo "no overlay at ${overlay}" >&2; exit 2; }

current_version="$(sed -nE 's/^ +ml\.model\/version: "([0-9]+)"$/\1/p' "${overlay}/rollout.yaml")"

write_rollout() { # version, percent ("" = no canary field)
  {
    echo "# Written by CI only (scripts/gitops-model.sh). Never edit by hand."
    echo "apiVersion: serving.kserve.io/v1beta1"
    echo "kind: InferenceService"
    echo "metadata:"
    echo "  name: churn"
    echo "  annotations:"
    echo "    ml.model/version: \"$1\""
    if [[ -n "$2" ]]; then
      echo "spec:"
      echo "  predictor:"
      echo "    canaryTrafficPercent: $2"
    fi
  } > "${overlay}/rollout.yaml"
}

case "$mode" in
  release)
    repository="${4:?}"
    digest="${5:?}"
    version="${6:?}"
    canary="${7:-}"
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "invalid digest: ${digest}" >&2; exit 2; }
    [[ "$version" =~ ^[0-9]+$ ]] || { echo "invalid model version: ${version}" >&2; exit 2; }
    [[ -z "$canary" || "$canary" =~ ^([1-9]|[1-9][0-9])$ ]] || { echo "canary must be 1-99: ${canary}" >&2; exit 2; }
    (cd "$overlay" && kustomize edit set image "model-image=${repository}@${digest}")
    write_rollout "$version" "$canary"
    echo "${environment}: model ${current_version:-none} → ${version}${canary:+ (canary ${canary} %)}"
    ;;
  traffic)
    percent="${4:?}"
    [[ "$percent" =~ ^([0-9]|[1-9][0-9]|100)$ ]] || { echo "percent must be 0-100: ${percent}" >&2; exit 2; }
    [[ -n "$current_version" ]] || { echo "no model version recorded in ${overlay}/rollout.yaml" >&2; exit 2; }
    write_rollout "$current_version" "$percent"
    echo "${environment}: model ${current_version} canary → ${percent} %"
    ;;
  *)
    echo "unknown mode: ${mode}" >&2; exit 2 ;;
esac

kustomize build "$overlay" >/dev/null
