# Postmortem 04: typosquatted dependency (drill)

**Impact:** none outside an isolated, offline container.

**Detection:** hash mismatch at install, and an unapproved package name in review.

**Root cause:** a look-alike name is easy to miss when adding a dependency.

**Resolution:** hash-locked installs plus an approved dependency list checked in CI.

**Action items:** review changes to dependencies.allow; hashes alone do not help if a bad package is locked on day one.
