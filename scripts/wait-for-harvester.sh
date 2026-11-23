#!/usr/bin/env bash
# Block until the Harvester API answers on the cluster VIP, or fail.
# Any HTTP status counts as "up": kube-vip answers TLS before the UI is ready,
# and the join nodes only need the join port to be listening.
#
# Usage: wait-for-harvester.sh <url> [timeout-seconds] [interval-seconds]
set -euo pipefail

url="${1:?usage: wait-for-harvester.sh <url> [timeout-seconds] [interval-seconds]}"
timeout="${2:-2700}"
interval="${3:-20}"

deadline=$((SECONDS + timeout))
echo "waiting up to ${timeout}s for ${url}" >&2

while [ "${SECONDS}" -lt "${deadline}" ]; do
  code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 "${url}" || true)

  if [ -n "${code}" ] && [ "${code}" != "000" ]; then
    echo "${url} answers with HTTP ${code}" >&2
    exit 0
  fi

  sleep "${interval}"
done

echo "no answer from ${url} after ${timeout}s; the first node has not finished installing" >&2
exit 1
