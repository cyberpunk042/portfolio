#!/usr/bin/env bash
# Pin a service's image digest in one environment overlay of the GitOps repo.
#
#   scripts/set-image.sh GITOPS_DIR SERVICE ENVIRONMENT IMAGE_REPOSITORY DIGEST
#
# Rewrites apps/<SERVICE>/overlays/<ENVIRONMENT>/kustomization.yaml with
# `kustomize edit set image`, then renders the overlay to prove it still builds.
# Prints the previous digest on stdout (empty if none) for the commit message.
set -euo pipefail

gitops_dir="${1:?usage: set-image.sh GITOPS_DIR SERVICE ENVIRONMENT IMAGE_REPOSITORY DIGEST}"
service="${2:?}"
environment="${3:?}"
repository="${4:?}"
digest="${5:?}"

[[ "$service" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "invalid service: ${service}" >&2; exit 2; }
[[ "$environment" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "invalid environment: ${environment}" >&2; exit 2; }
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "invalid digest: ${digest}" >&2; exit 2; }

overlay="${gitops_dir}/apps/${service}/overlays/${environment}"
[[ -f "${overlay}/kustomization.yaml" ]] || { echo "no overlay at ${overlay}" >&2; exit 2; }

previous="$(grep -Eo 'sha256:[0-9a-f]{64}' "${overlay}/kustomization.yaml" | head -n1 || true)"

(cd "$overlay" && kustomize edit set image "app-image=${repository}@${digest}")
kustomize build "$overlay" >/dev/null

echo "$previous"
