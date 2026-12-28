# Postmortem 06: release gate unavailable (drill)

**Impact:** normal deployments stopped; the running service was not affected.

**Detection:** ReleaseGateDown alert.

**Root cause:** the gate container was stopped (injected).

**Resolution:** used the audited break-glass path for an approved digest, then restored the gate.

**Action items:** review every break-glass entry; store the audit log off-host; consider running two gate instances.
