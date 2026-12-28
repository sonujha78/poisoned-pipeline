# Postmortem 03: secret committed to Git (drill)

**Impact:** a fake token was exposed in Git history of a throwaway repository.

**Detection:** gitleaks history scan found it even after the file was deleted.

**Root cause:** no check ran before the commit.

**Resolution:** rotated the credential, confirmed the old one is rejected, enabled a pre-commit hook.

**Action items:** rotate first and clean history second; keep the CI history scan, since local hooks can be skipped.
