#!/usr/bin/env bash
# Open a Latitude out-of-band serial console for one server and wait until it
# reports connected. Re-running is safe: an existing connection is reused.
#
# Usage: enable-oob.sh <server-id>
# Environment: LATITUDESH_TOKEN, LATITUDESH_SSH_KEY_ID, OOB_TIMEOUT
set -euo pipefail

server_id="${1:?usage: enable-oob.sh <server-id>}"
: "${LATITUDESH_TOKEN:?LATITUDESH_TOKEN is not set}"
: "${LATITUDESH_SSH_KEY_ID:?LATITUDESH_SSH_KEY_ID is not set}"
timeout="${OOB_TIMEOUT:-180}"
api="https://api.latitude.sh"

headers=(
  -H "Authorization: Bearer ${LATITUDESH_TOKEN}"
  -H "Accept: application/vnd.api+json"
  -H "Content-Type: application/vnd.api+json"
)

payload=$(printf '{"data":{"type":"out_of_band","attributes":{"ssh_key_id":"%s"}}}' "${LATITUDESH_SSH_KEY_ID}")
response_file=$(mktemp)
trap 'rm -f "${response_file}"' EXIT

code=$(curl -sS --max-time 30 -o "${response_file}" -w '%{http_code}' -X POST \
  "${api}/servers/${server_id}/out_of_band_connection" "${headers[@]}" --data "${payload}")

case "${code}" in
  200 | 201 | 204) echo "out-of-band requested for ${server_id}" >&2 ;;
  409 | 422) echo "out-of-band already configured for ${server_id} (HTTP ${code})" >&2 ;;
  *)
    echo "could not request out-of-band for ${server_id} (HTTP ${code}): $(cat "${response_file}")" >&2
    exit 1
    ;;
esac

deadline=$((SECONDS + timeout))
while [ "${SECONDS}" -lt "${deadline}" ]; do
  body=$(curl -sS --max-time 30 "${api}/servers/${server_id}/out_of_band_connection" "${headers[@]}")

  if printf '%s' "${body}" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"connected"'; then
    echo "out-of-band console connected for ${server_id}" >&2
    exit 0
  fi

  if printf '%s' "${body}" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"failed"'; then
    echo "out-of-band connection failed for ${server_id}: ${body}" >&2
    exit 1
  fi

  sleep 5
done

echo "timed out after ${timeout}s waiting for the out-of-band console of ${server_id}" >&2
exit 1
