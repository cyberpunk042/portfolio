#!/usr/bin/env bash
# Install the pinned, checksum-verified linters used by scripts/lint-catalog.sh
# into DIR (default: $RUNNER_TEMP/lint-tools or ./.lint-tools) and print DIR.
#
#   PATH="$(scripts/install-lint-tools.sh):$PATH" scripts/lint-catalog.sh
#
# Bump a version and its checksum together.
#   actionlint  sha256 from the release's actionlint_<v>_checksums.txt
#   ShellCheck  the release publishes no checksum file; this sha256 was
#               computed from the official release asset when it was pinned
#   zizmor      pip --require-hashes with scripts/catalog-lint-requirements.txt
set -euo pipefail

ACTIONLINT_VERSION="1.7.12"
ACTIONLINT_SHA256="8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8" # linux_amd64
SHELLCHECK_VERSION="0.11.0"
SHELLCHECK_SHA256="8c3be12b05d5c177a04c29e3c78ce89ac86f1595681cab149b65b97c4e227198" # linux.x86_64

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dest="${1:-${RUNNER_TEMP:-${repo_root}}/.lint-tools}"
mkdir -p "$dest"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch() { # url, sha256, file
  curl -fsSL --retry 3 -o "${tmp}/$3" "$1"
  echo "$2  ${tmp}/$3" | sha256sum --check --strict --quiet
}

fetch "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_amd64.tar.gz" \
  "$ACTIONLINT_SHA256" actionlint.tgz
tar -xzf "${tmp}/actionlint.tgz" -C "$dest" actionlint

fetch "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.x86_64.tar.xz" \
  "$SHELLCHECK_SHA256" shellcheck.txz
tar -xJf "${tmp}/shellcheck.txz" -C "$tmp"
install -m 0755 "${tmp}/shellcheck-v${SHELLCHECK_VERSION}/shellcheck" "${dest}/shellcheck"

python3 -m venv "${dest}/venv"
"${dest}/venv/bin/pip" install --quiet --disable-pip-version-check --require-hashes --only-binary=:all: \
  -r "${repo_root}/scripts/catalog-lint-requirements.txt"
ln -sf "${dest}/venv/bin/zizmor" "${dest}/zizmor"

"${dest}/actionlint" -version >&2
"${dest}/shellcheck" --version | sed -n 2p >&2
"${dest}/zizmor" --version >&2
echo "$dest"
