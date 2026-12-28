#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
GATE=http://localhost:8200
TOKEN=$(grep '^ADMIN_TOKEN=' .env | cut -d= -f2)
sql() { docker compose --env-file .env -f deploy/gate.yaml exec -T gate-db psql -U gate -d gate -tAc "$1"; }
evaluate() { curl -fsS --max-time 600 "$GATE/v1/evaluate" -H 'Content-Type: application/json' -d "{\"ref\":\"$1\"}"; }

echo "== INJECT: ship a release with a vulnerable library"
docker build -q -t drill/orders-api:vuln incidents/01-new-cve >/dev/null
SRC=drill/orders-api:vuln ./scripts/release.sh drill1 >/dev/null 2>&1
BAD=$(cat artifacts/last-release.txt)
for id in $(evaluate "$BAD" | jq -r '.reasons[]' | awk '{print $2}' | sort -u); do
  curl -fsS "$GATE/v1/exceptions" -H "X-Admin-Token: $TOKEN" -H 'Content-Type: application/json' \
    -d "{\"vuln_id\":\"$id\",\"reason\":\"DRILL: before disclosure\",\"approved_by\":\"drill\",\"expires\":\"$(date -d '+1 day' +%F)\"}" >/dev/null
done
./scripts/deploy.sh "$BAD" >/dev/null

echo "== DETECT: disclosure day, re-check what is running"
START=$(date +%s)
sql "DELETE FROM exceptions WHERE reason LIKE 'DRILL%'" >/dev/null
evaluate "$(sql "SELECT ref FROM deployments WHERE service='orders-api'")" | jq '{allowed, reasons}'

echo "== INVESTIGATE: who has urllib3?"
curl -fsS "$GATE/v1/impact?package=urllib3" | jq -c '.[] | {service, version}'

echo "== FIX: release and deploy a clean build"
./scripts/release.sh fix1 >/dev/null 2>&1
./scripts/deploy.sh >/dev/null

echo "== VERIFY"
curl -fsS "$GATE/v1/impact?package=urllib3" | jq -e 'all(.version != "1.26.4")'
echo "Recovered in $(( $(date +%s) - START ))s"
