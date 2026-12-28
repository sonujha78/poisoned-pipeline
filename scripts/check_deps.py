#!/usr/bin/env python3
"""Fail if a lock file contains a package that nobody has approved."""
import re
import sys
from pathlib import Path

approved = set(Path(__file__).resolve().parent.parent.joinpath("dependencies.allow").read_text().split())
found = set()
for path in sys.argv[1:]:
    found |= set(re.findall(r"^([A-Za-z0-9._-]+)==", Path(path).read_text(), re.M))

unknown = sorted(found - approved)
if unknown:
    sys.exit(f"Unapproved dependencies: {', '.join(unknown)}")
print(f"{len(found)} dependencies, all approved")
