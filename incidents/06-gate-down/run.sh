#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
gate() { docker compose --env-file .env -f deploy/gate.yaml "$@"; }
trap 'gate start release-gate >/dev/null 2>&1' EXIT

echo "== INJECT: stop the release gate"
gate stop release-gate >/dev/null 2>&1

echo "== VERIFY: normal deploy fails closed"
if ./scripts/deploy.sh; then echo "FAIL: deployed without gate"; exit 1; fi

echo "== DETECT: alert"
sleep 50
curl -fsS localhost:9190/api/v1/alerts | jq -r '.data.alerts[] | "\(.labels.alertname) \(.state)"' | grep 'ReleaseGateDown firing'

echo "== MITIGATE: unsigned image is still refused"
BAD=$(docker image inspect localhost:5005/unsigned-demo:1 --format '{{range .RepoDigests}}{{println .}}{{end}}' | grep '^localhost:5005/unsigned-demo@')
if ./scripts/break-glass.sh "$BAD" "drill"; then echo "FAIL"; exit 1; fi

echo "== MITIGATE: approved release can go out, with an audit record"
./scripts/break-glass.sh "$(cat artifacts/last-release.txt)" "DRILL: gate outage"
tail -1 artifacts/break-glass.log

echo "== FIX: restore the gate"
gate up -d --wait release-gate >/dev/null 2>&1 && echo "gate healthy"
