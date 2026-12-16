#!/usr/bin/env bash
# Install a pinned, checksum-verified kustomize into /usr/local/bin.
# Bump VERSION and SHA256 together (from the release's checksums.txt).
set -euo pipefail

VERSION="5.8.3"
SHA256="cb9e31198d3f63b44848bd0afc4c8efc56e6cfef9c93a4a39a211940e6decd61" # linux_amd64

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "${tmp}/kustomize.tgz" \
  "https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2Fv${VERSION}/kustomize_v${VERSION}_linux_amd64.tar.gz"
echo "${SHA256}  ${tmp}/kustomize.tgz" | sha256sum --check --strict
tar -xzf "${tmp}/kustomize.tgz" -C "$tmp" kustomize
sudo install -m 0755 "${tmp}/kustomize" /usr/local/bin/kustomize
kustomize version
