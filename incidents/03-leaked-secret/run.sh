#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
GATE=http://localhost:8200
git init -q "$TMP"

echo "== INJECT: commit a fake token in a throwaway repo"
echo "GITHUB_TOKEN=ghp_$(openssl rand -hex 18)" > "$TMP/config.env"
git -C "$TMP" add . && git -C "$TMP" commit -qm "add config"
git -C "$TMP" rm -q config.env && git -C "$TMP" commit -qm "remove config"

echo "== DETECT: file is deleted, history still leaks"
if gitleaks git --redact --no-banner "$TMP"; then echo "FAIL: not detected"; exit 1; fi

echo "== FIX: rotate the credential (demo on the gate admin token)"
OLD=$(grep '^ADMIN_TOKEN=' .env | cut -d= -f2)
sed -i "s/^ADMIN_TOKEN=.*/ADMIN_TOKEN=$(openssl rand -hex 16)/" .env
NEW=$(grep '^ADMIN_TOKEN=' .env | cut -d= -f2)
docker compose --env-file .env -f deploy/gate.yaml up -d --wait >/dev/null 2>&1
status() {
  curl -s -o /dev/null -w '%{http_code}' "$GATE/v1/exceptions" -H "X-Admin-Token: $1" -H 'Content-Type: application/json' \
    -d '{"vuln_id":"DRILL-ROTATE","reason":"DRILL: rotation check","approved_by":"drill","expires":"2000-01-01"}'
}
echo "old token: $(status "$OLD")   new token: $(status "$NEW")"
[ "$(status "$OLD")" = 401 ] && [ "$(status "$NEW")" = 201 ]

echo "== PREVENT: pre-commit hook blocks the next leak"
echo "GITHUB_TOKEN=ghp_$(openssl rand -hex 18)" > "$TMP/again.env"
git -C "$TMP" config core.hooksPath "$ROOT/.githooks"
git -C "$TMP" add again.env
if git -C "$TMP" commit -qm "leak again" 2>/dev/null; then echo "FAIL: hook did not block"; exit 1; fi
echo "commit blocked by hook"
