import base64, json, logging, os, re, subprocess, tempfile
from contextlib import asynccontextmanager
from datetime import date

import psycopg
from fastapi import FastAPI, Header, HTTPException, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, generate_latest
from pydantic import BaseModel, Field

from policy import evaluate

logging.basicConfig(level=logging.INFO, format="%(message)s")
log = logging.getLogger("gate")
DB_URL, ADMIN_TOKEN = os.environ["DATABASE_URL"], os.environ["ADMIN_TOKEN"]
REF_RE = re.compile(r"^localhost:5005/[a-z0-9/_-]+@sha256:[0-9a-f]{64}$")
DECISIONS = Counter("gate_decisions_total", "Release decisions", ["result"])
for r in ("allow", "deny"):
    DECISIONS.labels(r)
RUNNING = Gauge("gate_running_unfixed_high_critical",
                "Unfixed High/Critical findings in running services", ["service"])

SCHEMA = """
CREATE TABLE IF NOT EXISTS decisions (id SERIAL PRIMARY KEY, ref TEXT, allowed BOOL,
  detail JSONB, created TIMESTAMPTZ DEFAULT now());
CREATE TABLE IF NOT EXISTS packages (ref TEXT, name TEXT, version TEXT,
  PRIMARY KEY (ref, name, version));
CREATE TABLE IF NOT EXISTS deployments (service TEXT PRIMARY KEY, ref TEXT,
  updated TIMESTAMPTZ DEFAULT now());
CREATE TABLE IF NOT EXISTS exceptions (id SERIAL PRIMARY KEY, vuln_id TEXT, reason TEXT,
  approved_by TEXT, expires DATE, created TIMESTAMPTZ DEFAULT now());
"""


def db():
    return psycopg.connect(DB_URL, connect_timeout=3)


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=600)


def cosign(command, ref, *extra):
    return run("cosign", command, "--key", "/keys/cosign.pub",
               "--insecure-ignore-tlog=true", *extra, ref)


def attested_sbom(ref):
    out = cosign("verify-attestation", ref, "--type", "cyclonedx")
    if out.returncode != 0:
        return None
    sboms = []
    for line in out.stdout.splitlines():
        env = json.loads(line)
        payload = env.get("payload") or env["dsseEnvelope"]["payload"]
        sboms.append(json.loads(base64.b64decode(payload))["predicate"])
    return max(sboms, key=lambda s: s.get("metadata", {}).get("timestamp", ""), default=None)


def scan(sbom):
    with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
        json.dump(sbom, f)
        f.flush()
        out = run("grype", f"sbom:{f.name}", "-q", "-o", "json")
    if out.returncode != 0:
        log.error(out.stderr)
        raise HTTPException(503, "scanner unavailable, failing closed")
    return json.loads(out.stdout)["matches"]


@asynccontextmanager
async def lifespan(_: FastAPI):
    with db() as conn:
        conn.execute(SCHEMA)
    yield


app = FastAPI(title="release-gate", lifespan=lifespan)


class Release(BaseModel):
    ref: str


class Deployment(Release):
    service: str = Field(pattern=r"^[a-z0-9-]{1,50}$")


class PolicyException(BaseModel):
    vuln_id: str = Field(min_length=5)
    reason: str = Field(min_length=10)
    approved_by: str = Field(min_length=2)
    expires: date


def check(ref):
    if not REF_RE.match(ref):
        raise HTTPException(422, "ref must be a digest from the local registry")


@app.get("/health")
def health():
    with db() as conn:
        conn.execute("SELECT 1")
    return {"status": "ok"}


@app.post("/v1/evaluate")
def evaluate_release(release: Release):
    check(release.ref)
    signed = cosign("verify", release.ref).returncode == 0
    sbom = attested_sbom(release.ref)
    matches = scan(sbom) if sbom else []
    with db() as conn:
        exceptions = dict(conn.execute(
            "SELECT vuln_id, max(expires) FROM exceptions GROUP BY vuln_id").fetchall())
        result = evaluate(signed, sbom is not None, matches, exceptions)
        conn.execute("INSERT INTO decisions (ref, allowed, detail) VALUES (%s, %s, %s)",
                     (release.ref, result["allowed"], json.dumps(result)))
        if sbom:
            rows = [(release.ref, c["name"], c.get("version", ""))
                    for c in sbom.get("components", []) if c.get("type") != "file"]
            conn.cursor().executemany(
                "INSERT INTO packages VALUES (%s, %s, %s) ON CONFLICT DO NOTHING", rows)
    DECISIONS.labels("allow" if result["allowed"] else "deny").inc()
    log.info(json.dumps({"ref": release.ref, **result}))
    return result


@app.post("/v1/deployments", status_code=201)
def record_deployment(d: Deployment):
    check(d.ref)
    with db() as conn:
        last = conn.execute("SELECT allowed FROM decisions WHERE ref=%s "
                            "ORDER BY id DESC LIMIT 1", (d.ref,)).fetchone()
        if not last or not last[0]:
            raise HTTPException(409, "ref has no allow decision")
        conn.execute("INSERT INTO deployments (service, ref) VALUES (%s, %s) "
                     "ON CONFLICT (service) DO UPDATE SET ref=EXCLUDED.ref, updated=now()",
                     (d.service, d.ref))
    return d


@app.get("/v1/impact")
def impact(package: str):
    with db() as conn:
        rows = conn.execute(
            "SELECT d.service, p.name, p.version, d.ref FROM deployments d "
            "JOIN packages p USING (ref) WHERE p.name = %s ORDER BY 1", (package,)).fetchall()
    return [dict(zip(("service", "package", "version", "ref"), r)) for r in rows]


@app.post("/v1/exceptions", status_code=201)
def add_exception(e: PolicyException, x_admin_token: str = Header("")):
    if x_admin_token != ADMIN_TOKEN:
        raise HTTPException(401, "admin token required")
    with db() as conn:
        conn.execute("INSERT INTO exceptions (vuln_id, reason, approved_by, expires) "
                     "VALUES (%s, %s, %s, %s)",
                     (e.vuln_id, e.reason, e.approved_by, e.expires))
    return e


@app.get("/metrics")
def metrics():
    with db() as conn:
        rows = conn.execute(
            "SELECT d.service, (SELECT (detail->>'unfixed_high_critical')::int "
            "FROM decisions WHERE ref=d.ref ORDER BY id DESC LIMIT 1) "
            "FROM deployments d").fetchall()
    for service, count in rows:
        RUNNING.labels(service).set(count)
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
