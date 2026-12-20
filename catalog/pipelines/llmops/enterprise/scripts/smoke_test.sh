#!/usr/bin/env bash
# Smoke test a deployed assistant revision, signed in with Entra ID:
#   1. /healthz answers (the only path open without a token)
#   2. /ask without a token is refused with 401
#   3. /ask with a token answers with at least one source, from the index
#      the release pinned on this revision (EXPECTED_INDEX)
#   4. an invalid request is refused with 422
#
#   API_SCOPE=api://<client-id>/.default EXPECTED_INDEX=ledgerly-docs-… \
#     scripts/smoke_test.sh BASE_URL
#
# Needs an Azure CLI sign-in as an identity the app accepts (in CI, the
# evaluation identity after azure/login), plus curl and jq.
set -euo pipefail

url="${1:?usage: smoke_test.sh BASE_URL}"
url="${url%/}"
scope="${API_SCOPE:?API_SCOPE must be set, e.g. api://<client-id>/.default}"
expected_index="${EXPECTED_INDEX:?EXPECTED_INDEX must be set to the index of this revision}"
attempts="${SMOKE_ATTEMPTS:-10}"

# A revision with no traffic is scaled to zero: the first request starts it.
for ((i = 1; i <= attempts; i++)); do
  if curl -fsS --max-time 20 "${url}/healthz" >/dev/null; then break; fi
  ((i == attempts)) && { echo "::error title=smoke::/healthz never became ready"; exit 1; }
  sleep "${SMOKE_DELAY_SECONDS:-6}"
done
echo "ok   /healthz"

question='{"question":"How much does the Pro plan cost per month?"}'

code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 \
  -H 'content-type: application/json' -d "$question" "${url}/ask")"
[[ "$code" == "401" ]] || { echo "::error title=smoke::/ask without a token returned ${code}, expected 401"; exit 1; }
echo "ok   /ask without a token → 401"

token="$(az account get-access-token --scope "$scope" --query accessToken -o tsv)"
[[ -n "$token" ]] || { echo "::error title=smoke::no token for ${scope}"; exit 1; }
[[ -n "${GITHUB_ACTIONS:-}" ]] && echo "::add-mask::${token}"

body="$(curl -fsS --max-time 60 -H "authorization: Bearer ${token}" \
  -H 'content-type: application/json' -d "$question" "${url}/ask")"
version="$(jq -er '.prompt.version' <<<"$body")"
index="$(jq -er '.index' <<<"$body")"
jq -er '.answer | select(length > 0)' <<<"$body" >/dev/null \
  || { echo "::error title=smoke::/ask returned an empty answer"; exit 1; }
jq -er '.sources | select(length > 0)' <<<"$body" >/dev/null \
  || { echo "::error title=smoke::/ask retrieved no source"; exit 1; }
[[ "$index" == "$expected_index" ]] \
  || { echo "::error title=smoke::the revision answers from ${index}, expected ${expected_index}"; exit 1; }
echo "ok   /ask with a token → answered from ${index} with prompt version ${version}"

code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 -H "authorization: Bearer ${token}" \
  -H 'content-type: application/json' -d '{"question":""}' "${url}/ask")"
[[ "$code" == "422" ]] || { echo "::error title=smoke::invalid input returned ${code}, expected 422"; exit 1; }
echo "ok   invalid input → 422"
