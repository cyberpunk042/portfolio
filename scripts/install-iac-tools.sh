#!/usr/bin/env bash
# Install the pinned, checksum-verified tools used by scripts/lint-iac.sh into
# DIR (default: $RUNNER_TEMP/iac-tools or ./.iac-tools) and print DIR.
#
#   PATH="$(scripts/install-iac-tools.sh):$PATH" scripts/lint-iac.sh
#
# Bump a version and its checksum together. Every sha256 below is copied from
# the vendor's published checksum file for that exact release:
#   Terraform   terraform_<v>_SHA256SUMS on releases.hashicorp.com
#   TFLint      checksums.txt of the GitHub release (also for each ruleset)
#   Trivy       trivy_<v>_checksums.txt of the GitHub release
#   Conftest    checksums.txt of the GitHub release
#
# TFLint rulesets are placed in TFLint's plugin directory directly instead of
# `tflint --init`, which resolves releases through the GitHub API: the install
# stays deterministic and needs no token. The directory is printed as
# TFLINT_PLUGIN_DIR=... on stderr; lint-iac.sh derives it from DIR.
set -euo pipefail
# No update/telemetry check from `terraform version` (documented opt-out).
export CHECKPOINT_DISABLE=1

TERRAFORM_VERSION="1.17.3"
TERRAFORM_SHA256="c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510" # linux_amd64
TFLINT_VERSION="0.66.0"
TFLINT_SHA256="22be11cadc25cd02401e94c0ccc91aa63467debb8485c2a755d98f4c0a9d1e2e" # linux_amd64
TFLINT_AWS_VERSION="0.50.0"
TFLINT_AWS_SHA256="cdd433fdbc0929e7b9f9709dd9e72237fdfe1fc235674445c284b1e4b94a5c26"
TFLINT_GOOGLE_VERSION="0.41.0"
TFLINT_GOOGLE_SHA256="efb3910bbc9f0b90bebd76d475ca6cd2cf04a032f6cddc8fa7a334e5011da6d6"
TFLINT_AZURERM_VERSION="0.33.0"
TFLINT_AZURERM_SHA256="cd372389bd9ef17096ed7a9fbd856c0122521df141301685e974b269322819a8"
TRIVY_VERSION="0.77.0"
TRIVY_SHA256="c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6" # Linux-64bit
CONFTEST_VERSION="0.71.1"
CONFTEST_SHA256="c3f6b2a753bd56e377a1e51a95ae3e057f926f2e9139f7d5b5dfbbaf810f7985" # Linux_x86_64

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dest="${1:-${RUNNER_TEMP:-${repo_root}}/.iac-tools}"
mkdir -p "$dest"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch() { # url, sha256, file
  curl -fsSL --retry 3 -o "${tmp}/$3" "$1"
  echo "$2  ${tmp}/$3" | sha256sum --check --strict --quiet
}

fetch "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
  "$TERRAFORM_SHA256" terraform.zip
unzip -oq "${tmp}/terraform.zip" terraform -d "$dest"

fetch "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_amd64.zip" \
  "$TFLINT_SHA256" tflint.zip
unzip -oq "${tmp}/tflint.zip" tflint -d "$dest"

plugins="${dest}/tflint-plugins"
for ruleset in "aws:${TFLINT_AWS_VERSION}:${TFLINT_AWS_SHA256}" "google:${TFLINT_GOOGLE_VERSION}:${TFLINT_GOOGLE_SHA256}" \
  "azurerm:${TFLINT_AZURERM_VERSION}:${TFLINT_AZURERM_SHA256}"; do
  IFS=: read -r name version sha <<<"$ruleset"
  fetch "https://github.com/terraform-linters/tflint-ruleset-${name}/releases/download/v${version}/tflint-ruleset-${name}_linux_amd64.zip" \
    "$sha" "ruleset-${name}.zip"
  target="${plugins}/github.com/terraform-linters/tflint-ruleset-${name}/${version}"
  mkdir -p "$target"
  unzip -oq "${tmp}/ruleset-${name}.zip" "tflint-ruleset-${name}" -d "$target"
done

fetch "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz" \
  "$TRIVY_SHA256" trivy.tgz
tar -xzf "${tmp}/trivy.tgz" -C "$dest" trivy

fetch "https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}/conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz" \
  "$CONFTEST_SHA256" conftest.tgz
tar -xzf "${tmp}/conftest.tgz" -C "$dest" conftest

"${dest}/terraform" version | sed -n 1p >&2
"${dest}/tflint" --version | sed -n 1p >&2
"${dest}/trivy" --version | sed -n 1p >&2
"${dest}/conftest" --version | sed -n 1p >&2
echo "TFLINT_PLUGIN_DIR=${plugins}" >&2
echo "$dest"
