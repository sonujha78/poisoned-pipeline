# Postmortem 02: release tag overwritten (drill)

**Impact:** none. The running service is pinned to a signed digest.

**Detection:** the `stable` tag resolved to a different digest.

**Root cause:** tags are movable, and anyone with push access could overwrite one.

**Resolution:** the gate rejected the unsigned digest and the tag was restored.

**Action items:** deploy only by digest; restrict registry push access; alert when a release tag moves.
