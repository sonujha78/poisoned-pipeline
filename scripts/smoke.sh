#!/usr/bin/env bash
set -euo pipefail
BASE="${BASE:-http://localhost:8100}"

curl -fsS "$BASE/health" | grep -q '"ok"'
curl -fsS -X POST "$BASE/orders" -H 'Content-Type: application/json' \
  -d '{"item":"smoke-test","qty":1}' | grep -q '"id"'
curl -fsS "$BASE/orders" | grep -q 'smoke-test'

code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/orders" \
  -H 'Content-Type: application/json' -d '{"item":"bad","qty":0}')
[ "$code" = "422" ]

echo "smoke test passed"
