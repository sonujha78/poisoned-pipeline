#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; chmod 755 "$TMP"
W=psycopq-1.0.0-py3-none-any.whl
box() { docker run --rm --network none -v "$TMP:/p:ro" python:3.13-slim sh -c "$1"; }
make() { python3 incidents/04-typosquat/make_wheel.py "$TMP/$W" "$1"; }

echo "== INJECT: no protection, fake package runs its code"
make "open('/tmp/PWNED','w').write('drill')"
box "pip install -q --no-index /p/$W 2>/dev/null && python -c 'import psycopq' && test -f /tmp/PWNED" && echo "marker written"

echo "== PREVENT 1: hash lock rejects a swapped package"
make "REVIEWED = True"
echo "psycopq==1.0.0 --hash=sha256:$(sha256sum "$TMP/$W" | cut -d' ' -f1)" > "$TMP/lock.txt"
make "open('/tmp/PWNED','w').write('drill')"
if box "pip install -q --no-index --find-links /p --require-hashes -r /p/lock.txt" > "$TMP/out" 2>&1; then echo "FAIL"; exit 1; fi
grep -o 'DO NOT MATCH THE HASHES' "$TMP/out"

echo "== PREVENT 2: review gate rejects an unapproved name"
cp app/requirements.txt "$TMP/poisoned.txt"; echo "psycopq==1.0.0" >> "$TMP/poisoned.txt"
if python3 scripts/check_deps.py "$TMP/poisoned.txt"; then echo "FAIL"; exit 1; fi

echo "== VERIFY: real lock files are clean"
python3 scripts/check_deps.py app/requirements.txt gate/requirements.txt
