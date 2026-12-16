#!/usr/bin/env bash
# Render the Helm chart for every environment and validate the result.
#
#   scripts/validate-manifests.sh [KUBERNETES_VERSION]     (default 1.36.0)
#
#   1. helm lint --strict             chart structure, template errors
#   2. helm template | kubeconform    every object against the Kubernetes
#                                     OpenAPI schema of the target version,
#                                     -strict rejects unknown fields
# Needs helm and kubeconform on PATH. No cluster access.
set -euo pipefail

k8s_version="${1:-1.36.0}"
chart=deploy/helm/app
# Placeholder image: rendering requires a digest, validation doesn't care which.
fake_digest="sha256:$(printf '0%.0s' {1..64})"

for values in deploy/helm/values-*.yaml; do
  env_name="$(basename "$values" .yaml)"
  env_name="${env_name#values-}"
  echo "── ${env_name}"
  helm lint "$chart" --strict -f "$values" \
    --set image.repository=registry.example/app --set "image.digest=${fake_digest}"
  helm template "$env_name" "$chart" -f "$values" \
    --set image.repository=registry.example/app --set "image.digest=${fake_digest}" \
    | kubeconform -strict -summary -kubernetes-version "$k8s_version"
done
