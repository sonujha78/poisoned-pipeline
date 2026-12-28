#!/usr/bin/env bash
# Fail if any GitHub Action is not pinned to a full commit SHA
set -euo pipefail
DIR="${1:-.github/workflows}"
bad=$(grep -rhE '^[[:space:]]*(- )?uses:' "$DIR" | grep -vE 'uses:[[:space:]]*(\./|[^@]+@[0-9a-f]{40}([[:space:]]|$))' || true)
if [ -n "$bad" ]; then echo "Unpinned actions:"; echo "$bad"; exit 1; fi
echo "all actions pinned by SHA"
