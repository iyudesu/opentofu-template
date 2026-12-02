#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Post-apply smoke test (reads outputs only - costs nothing extra).
#   ./scripts/smoke-test.sh dev
# For every enabled cloud: waits for the load balancer URL to answer HTTP 200
# with the nginx hello page (VM first boot + health checks take 2-6 minutes).
# ---------------------------------------------------------------------------
set -uo pipefail
ENV="${1:?usage: smoke-test.sh <dev|sit|uat|prod>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/envs/$ENV" || { echo "no such environment: envs/$ENV"; exit 1; }

command -v jq >/dev/null || { echo "jq is required (brew install jq)"; exit 1; }
ENDPOINTS=$(tofu output -json endpoints)
TIMEOUT="${SMOKE_TIMEOUT:-600}"
FAIL=0

for cloud in $(echo "$ENDPOINTS" | jq -r 'keys[]'); do
  url=$(echo "$ENDPOINTS" | jq -r --arg c "$cloud" '.[$c].app_url // empty')
  if [ -z "$url" ] || [ "$url" = "http://" ]; then echo "[$cloud] no load balancer - skipped"; continue; fi
  echo "[$cloud] waiting for $url (up to ${TIMEOUT}s)..."
  start=$(date +%s); ok=0
  while [ $(( $(date +%s) - start )) -lt "$TIMEOUT" ]; do
    body=$(curl -fsS --max-time 5 "$url" 2>/dev/null) && { ok=1; break; }
    sleep 10
  done
  if [ $ok -eq 1 ] && echo "$body" | grep -q "/ $ENV / $cloud"; then
    echo "[$cloud] PASS - $(echo "$body" | grep -o '<h1>.*</h1>')"
  else
    echo "[$cloud] FAIL - no healthy response from $url"; FAIL=1
  fi
  kube=$(echo "$ENDPOINTS" | jq -r --arg c "$cloud" '.[$c].kubeconfig // empty')
  [ -n "$kube" ] && echo "[$cloud] kubeconfig: $kube"
done
exit $FAIL
