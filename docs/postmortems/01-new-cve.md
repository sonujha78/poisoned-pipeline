# Postmortem 01: vulnerable library in a running service (drill)

**Impact:** orders-api ran urllib3 1.26.4, which has fixable High findings.

**Detection:** re-evaluating the running digest after disclosure returned deny.

**Root cause:** the release predated the disclosure. Scanning only at build time cannot catch this.

**Resolution:** found affected services with /v1/impact, then released and deployed a clean digest.

**Action items:** re-evaluate running digests on a schedule; expire exceptions quickly; alert on new fixable findings.
