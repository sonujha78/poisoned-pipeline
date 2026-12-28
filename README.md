# Poisoned Pipeline

A software supply chain security lab on one Linux machine, using Docker Compose (no Kubernetes).

It answers two production questions:

1. Can we prove that what we deploy is what we released?
2. When a dependency turns bad, can we quickly find which running services contain it?

> This is a self-built learning lab with simulated incidents. All "malicious" code is harmless.

## Why

A passing build does not mean a safe release. Tags can be moved, dependencies can be swapped, secrets stay in Git history, and a vulnerability may be disclosed after you have shipped. This project builds controls for each of these and then tests them.

## Architecture

```mermaid
flowchart LR
  Dev[Developer] --> GH[GitHub]
  GH --> CI[GitHub Actions<br/>secret scan, tests,<br/>dependency and pin checks]
  Dev --> Rel[release.sh<br/>SBOM, push, sign, attest]
  Rel --> Reg[(Local registry)]
  Dep[deploy.sh] --> Gate[Release Gate<br/>FastAPI]
  Gate --> Reg
  Gate --> DB[(PostgreSQL)]
  Dep -->|allowed digest only| App[orders-api]
  App --> ADB[(PostgreSQL)]
  Prom[Prometheus] --> Gate
  Prom --> AM[Alertmanager]
  Graf[Grafana] --> Prom
```

## Release flow

```mermaid
sequenceDiagram
  participant D as deploy.sh
  participant G as Release Gate
  participant R as Registry
  participant A as orders-api
  D->>G: evaluate(image digest)
  G->>R: verify signature and SBOM attestation
  G->>G: scan SBOM with Grype, apply policy
  alt allowed
    G-->>D: allow
    D->>A: start this digest, run smoke test
    D->>G: record deployment
  else denied or gate unavailable
    G-->>D: deny with reasons, or no answer
    Note over D: deployment stops (fail closed)
  end
```

## Policy

| Condition | Result |
|---|---|
| Signature missing or invalid | Deny |
| SBOM attestation missing or invalid | Deny |
| High or Critical finding with a fix | Deny |
| High or Critical finding without a fix | Allow and report |
| Approved exception that has not expired | Allow and record |

Blocking every finding would stop all releases, so the gate blocks what a team can act on.

## Release Gate API

| Endpoint | Purpose |
|---|---|
| `POST /v1/evaluate` | Allow or deny a digest, with reasons |
| `POST /v1/deployments` | Record an allowed deployment |
| `GET /v1/impact?package=name` | Running services that contain a package |
| `POST /v1/exceptions` | Time-limited exception (admin token) |
| `GET /metrics` | Prometheus metrics |

## Stack

Python, FastAPI, PostgreSQL, Docker Compose, GitHub Actions, Syft, Grype, Cosign, Gitleaks, Prometheus, Alertmanager, Grafana, Bash.

## Run it

Needs Docker with Compose, `jq`, `curl`, `openssl`, Python 3, Syft, Grype, Cosign 3 and Gitleaks.

```bash
git clone https://github.com/sonujha78/poisoned-pipeline.git
cd poisoned-pipeline

for v in POSTGRES_PASSWORD ADMIN_TOKEN COSIGN_PASSWORD GRAFANA_PASSWORD; do
  echo "$v=$(openssl rand -hex 16)"
done > .env

# create your own signing key (replaces the committed public key)
rm keys/cosign.pub
export COSIGN_PASSWORD="$(grep '^COSIGN_PASSWORD=' .env | cut -d= -f2)"
cosign generate-key-pair --output-key-prefix keys/cosign

docker compose -f deploy/registry.yaml up -d
docker compose --env-file .env -f deploy/compose.yaml up -d --build --wait
./scripts/release.sh
docker compose --env-file .env -f deploy/gate.yaml up -d --build --wait
./scripts/deploy.sh
docker compose --env-file .env -f deploy/monitoring.yaml up -d

# unsigned image used by incident 6
docker pull python:3.13-slim
docker tag python:3.13-slim localhost:5005/unsigned-demo:1
docker push localhost:5005/unsigned-demo:1
```

Grafana: `http://localhost:3100` (user `admin`). Prometheus: `http://localhost:9190`.

## Incidents

Run any drill with `./incidents/<folder>/run.sh`.

| Folder | Incident | Control | Lesson |
|---|---|---|---|
| `01-new-cve` | CVE disclosed after release | Stored SBOM, impact API | Build-time scanning is not enough |
| `02-tag-overwrite` | Release tag overwritten | Deploy by signed digest | A tag is not an identity |
| `03-leaked-secret` | Token committed | Rotation, pre-commit hook | Rotate first, clean up second |
| `04-typosquat` | Look-alike package | Hash lock, approved list | Review what you add, not only its hash |
| `05-ci-action` | Action tag moved | SHA pinning check | Pin what you execute |
| `06-gate-down` | Gate unavailable | Fail closed, break-glass | Emergencies need an audited path |

Postmortems are in `docs/postmortems/`.

## Repository layout

```text
app/          orders-api
gate/         Release Gate and policy tests
deploy/       Compose files
scripts/      release, deploy, scan, checks, break-glass
incidents/    six drills
monitoring/   Prometheus, Alertmanager, Grafana
docs/         postmortems
```

## Limitations

- Images are built, signed and published locally. CI does not publish images.
- Signing uses a local key and no transparency log. Production should use protected or keyless signing with a log.
- Build provenance is not generated.
- The SBOM is created by the release script. The gate verifies its signature but does not rebuild it.
- Only `/v1/exceptions` needs a token. The other endpoints rely on listening on localhost.
- The break-glass log is a local file.

## License

MIT
