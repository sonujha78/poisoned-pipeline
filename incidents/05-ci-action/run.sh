#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
A="$TMP/action"; git init -q "$A"
publish() { echo "echo $1" > "$A/action.sh"; git -C "$A" add .; git -C "$A" commit -qm "$1"; }
use() { git -C "$A" -c advice.detachedHead=false checkout -q "$1"; bash "$A/action.sh"; git -C "$A" checkout -q -; }

publish "build-ok"; git -C "$A" tag v1; PINNED=$(git -C "$A" rev-parse HEAD)

echo "== INJECT: attacker moves tag v1 to new code"
publish "STEALING-TOKEN-drill"; git -C "$A" tag -f v1 >/dev/null

echo "== DETECT: compare what each reference runs"
BY_TAG=$(use v1); BY_SHA=$(use "$PINNED")
echo "by tag: $BY_TAG"
echo "by sha: $BY_SHA"
[ "$BY_TAG" != "$BY_SHA" ] && [ "$BY_SHA" = "build-ok" ]

echo "== PREVENT: CI rejects unpinned actions"
mkdir "$TMP/wf"; echo "      - uses: some/action@v1" > "$TMP/wf/bad.yml"
if ./scripts/check_pins.sh "$TMP/wf"; then echo "FAIL"; exit 1; fi

echo "== VERIFY: our workflows"
./scripts/check_pins.sh
