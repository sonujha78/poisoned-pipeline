#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
REPO=localhost:5005/orders-api
GOOD=$(cat artifacts/last-release.txt)
digest() {
  curl -fsSI -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
    http://localhost:5005/v2/orders-api/manifests/stable | tr -d '\r' | awk 'tolower($1)=="docker-content-digest:"{print $2}'
}
push_stable() { docker tag "$1" "$REPO:stable"; docker push -q "$REPO:stable" >/dev/null; }

push_stable "$GOOD"; BEFORE=$(digest)

echo "== INJECT: overwrite the 'stable' tag with a tampered image"
printf 'FROM poisoned-pipeline/orders-api:dev\nUSER root\nRUN echo drill > /srv/TAMPERED\nUSER 10001\n' \
  | docker build -q -t drill/orders-api:tampered - >/dev/null
push_stable drill/orders-api:tampered; AFTER=$(digest)

echo "== DETECT: same tag, different digest"
echo "before: $BEFORE"
echo "after:  $AFTER"
[ "$BEFORE" != "$AFTER" ]

echo "== VERIFY: the gate rejects the new content"
if ./scripts/deploy.sh "$REPO@$AFTER"; then echo "FAIL: tampered image deployed"; exit 1; fi

echo "== VERIFY: production still runs the signed digest"
docker compose --env-file .env -f deploy/compose.yaml exec -T orders-api test ! -f /srv/TAMPERED
echo "running container is clean"

echo "== FIX: restore the tag"
push_stable "$GOOD"; [ "$(digest)" = "$BEFORE" ] && echo "tag restored"
