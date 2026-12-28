#!/usr/bin/env bash
set -euo pipefail
IMAGE="${1:-poisoned-pipeline/orders-api:dev}"
mkdir -p artifacts

syft "docker:$IMAGE" -q -o cyclonedx-json=artifacts/sbom.json
grype sbom:artifacts/sbom.json -q -o json > artifacts/vulns.json

echo "Components: $(jq '.components | length' artifacts/sbom.json)"
echo "--- by severity"
jq -r '.matches[].vulnerability.severity' artifacts/vulns.json | sort | uniq -c
echo "--- High/Critical with a fix available"
jq -r '.matches[]
  | select(.vulnerability.severity=="High" or .vulnerability.severity=="Critical")
  | select(.vulnerability.fix.state=="fixed")
  | "\(.vulnerability.severity) \(.artifact.name) \(.artifact.version) -> \(.vulnerability.fix.versions[0]) \(.vulnerability.id)"' \
  artifacts/vulns.json | sort -u
