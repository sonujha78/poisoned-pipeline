#!/usr/bin/env bash
# Emergency deploy while the gate is down: signed + previously allowed digests only
set -euo pipefail
cd "$(dirname "$0")/.."
REF="${1:?usage: break-glass.sh <ref> <reason>}"
REASON="${2:?a reason is required}"
[[ "$REF" =~ ^localhost:5005/[a-z0-9/_-]+@sha256:[0-9a-f]{64}$ ]] || { echo "DENIED: digest ref required"; exit 1; }

cosign verify --key keys/cosign.pub --insecure-ignore-tlog=true "$REF" >/dev/null 2>&1 \
  || { echo "DENIED: signature check failed"; exit 1; }
LAST=$(docker compose --env-file .env -f deploy/gate.yaml exec -T gate-db \
  psql -U gate -d gate -tAc "SELECT allowed FROM decisions WHERE ref='$REF' ORDER BY id DESC LIMIT 1")
[ "$LAST" = "t" ] || { echo "DENIED: no previous allow decision"; exit 1; }

mkdir -p artifacts
echo "$(date -Is) user=$USER ref=$REF reason=$REASON" >> artifacts/break-glass.log
ORDERS_IMAGE="$REF" docker compose --env-file .env -f deploy/compose.yaml up -d --no-build --force-recreate --wait orders-api
./scripts/smoke.sh
echo "BREAK-GLASS DEPLOYED (audited)"
