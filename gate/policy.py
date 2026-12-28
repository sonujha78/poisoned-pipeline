"""Pure release policy: no network or database, so it is easy to test."""
from datetime import date

BLOCKING = {"High", "Critical"}


def evaluate(signature_ok, attestation_ok, matches, exceptions=None, today=None):
    """matches: Grype 'matches' list. exceptions: {vuln_id: expiry date}."""
    exceptions = exceptions or {}
    today = today or date.today()
    reasons, excepted, unfixed = [], [], 0

    if not signature_ok:
        reasons.append("image signature missing or invalid")
    if not attestation_ok:
        reasons.append("SBOM attestation missing or invalid")

    for match in matches:
        vuln, pkg = match["vulnerability"], match["artifact"]
        if vuln["severity"] not in BLOCKING:
            continue
        if vuln.get("fix", {}).get("state") != "fixed":
            unfixed += 1
            continue
        expiry = exceptions.get(vuln["id"])
        if expiry and expiry >= today:
            excepted.append(vuln["id"])
            continue
        reasons.append(
            f"{vuln['severity']} {vuln['id']} in {pkg['name']} {pkg['version']} has a fix"
        )

    return {
        "allowed": not reasons,
        "reasons": sorted(set(reasons)),
        "excepted": sorted(set(excepted)),
        "unfixed_high_critical": unfixed,
    }
