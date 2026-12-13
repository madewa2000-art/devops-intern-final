#!/usr/bin/env bash
# healthcheck.sh: assert that the application answers HTTP 200.
#
# Usage: scripts/healthcheck.sh [URL]   (default: http://localhost:8080)
# Exit codes: 0 = healthy, 1 = wrong status, 2 = no response, 3 = curl missing.
set -euo pipefail

url="${1:-http://localhost:8080}"

if ! command -v curl >/dev/null 2>&1; then
  echo "FAIL: curl is not installed" >&2
  exit 3
fi

# -s silent, -o discard body, -w print only the status code,
# --max-time so a hung server fails instead of blocking forever.
if ! status="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url")"; then
  echo "FAIL: no response from $url (connection refused or timed out)" >&2
  exit 2
fi

if [ "$status" != "200" ]; then
  echo "FAIL: $url returned HTTP $status, expected 200" >&2
  exit 1
fi

echo "OK: $url returned HTTP 200"
