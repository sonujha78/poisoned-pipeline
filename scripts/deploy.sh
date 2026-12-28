#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GATE=http://localhost:8200
REF="${1:-$(cat artifacts/last-release.txt)}"
BODY=$(jq -nc --arg ref "$REF" '{ref:$ref}')

RESULT=$(curl -fsS --max-time 600 "$GATE/v1/evaluate" -H 'Content-Type: application/json' -d "$BODY") \
  || { echo "BLOCKED: release gate unavailable (fail closed)"; exit 1; }

if ! jq -e '.allowed == true' <<< "$RESULT" >/dev/null; then
  echo "BLOCKED:"; jq -r '.reasons[]' <<< "$RESULT"; exit 1
fi

ORDERS_IMAGE="$REF" docker compose --env-file .env -f deploy/compose.yaml up -d --no-build --wait orders-api
./scripts/smoke.sh
curl -fsS "$GATE/v1/deployments" -H 'Content-Type: application/json' \
  -d "$(jq -nc --arg ref "$REF" '{ref:$ref, service:"orders-api"}')" >/dev/null
echo "DEPLOYED: $REF"
