# Postmortem 05: CI action tag moved (drill)

**Impact:** none on this project; simulated in a local repository.

**Detection:** the same tag ran different code than the pinned commit.

**Root cause:** Git tags can be moved by whoever controls the action repository.

**Resolution:** pin actions by commit SHA, keep the token read-only, enforce with check_pins.sh in CI.

**Action items:** review SHA updates before merging; pin container images by digest too.
