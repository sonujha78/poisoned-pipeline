#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COSIGN_PASSWORD="$(grep '^COSIGN_PASSWORD=' .env | cut -d= -f2)"

SRC="${SRC:-poisoned-pipeline/orders-api:dev}"
REPO=localhost:5005/orders-api
TAG="${1:-$(git rev-parse --short HEAD)}"

./scripts/sbom-scan.sh "$SRC" >/dev/null
docker tag "$SRC" "$REPO:$TAG"
docker push -q "$REPO:$TAG" >/dev/null
REF=$(docker image inspect "$REPO:$TAG" --format '{{range .RepoDigests}}{{println .}}{{end}}' | grep "^$REPO@")

cosign sign --key keys/cosign.key --signing-config keys/signing-config.json -y "$REF"
cosign attest --key keys/cosign.key --signing-config keys/signing-config.json \
  --type cyclonedx --predicate artifacts/sbom.json -y "$REF"

# offline lab: no public transparency log, so tlog check is skipped
cosign verify --key keys/cosign.pub --insecure-ignore-tlog=true "$REF" >/dev/null
echo "$REF" > artifacts/last-release.txt
echo "Released and verified: $REF"
