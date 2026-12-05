#!/usr/bin/env python3
"""Reject deployable systemd components in a garnet live root."""

import os
from pathlib import Path
import re
import sys


SYSTEMD_COMPONENT = re.compile(
    r"^(?:systemd(?:[-.].*)?|libsystemd[^/]*|pam_systemd[^/]*|"
    r"libnss_systemd[^/]*|org\.freedesktop\.(?:systemd1|login1|resolve1|"
    r"hostname1|timedate1|locale1)(?:\..*)?)$"
)
ELF_REFERENCES = (
    b"libsystemd.so",
    b"libsystemd-shared-",
    b"org.freedesktop.login1\0",
    b"org.freedesktop.systemd1\0",
    b"/run/systemd/",
)
DEPLOYMENT_DIRS = ("bin", "sbin", "etc", "lib", "lib64", "usr", "opt")


def audit(root):
    seen = set()
    for directory in DEPLOYMENT_DIRS:
        start = root / directory
        if start.is_symlink() or not start.is_dir():
            continue
        for base, dirs, files in os.walk(start, followlinks=False):
            for name in sorted(dirs + files):
                path = Path(base) / name
                relative = path.relative_to(root)
                if SYSTEMD_COMPONENT.fullmatch(name):
                    yield relative, "systemd component"
                if path.is_symlink():
                    if any(SYSTEMD_COMPONENT.fullmatch(part)
                           for part in Path(os.readlink(path)).parts):
                        yield relative, "systemd symlink target"
                    continue
                if not path.is_file():
                    continue
                stat = path.stat()
                identity = stat.st_dev, stat.st_ino
                if identity in seen:
                    continue
                seen.add(identity)
                with path.open("rb") as stream:
                    if stream.read(4) != b"\x7fELF":
                        continue
                    # Include optional runtime lookups as well as DT_NEEDED.
                    # Even an optional dependency is outside this profile.
                    contents = stream.read()
                for reference in ELF_REFERENCES:
                    if reference in contents:
                        yield relative, reference.rstrip(b"\0").decode()


def main():
    if len(sys.argv) != 2 or not Path(sys.argv[1]).is_dir():
        print("Usage: audit-garnet-root.py DEPLOYMENT_ROOT", file=sys.stderr)
        return 2
    findings = list(audit(Path(sys.argv[1]).resolve()))
    for path, reason in findings:
        print(f"{path}: {reason}", file=sys.stderr)
    if findings:
        print(f"garnet root rejected ({len(findings)} findings)", file=sys.stderr)
        return 1
    print("garnet root passed the systemd component audit")
    return 0


if __name__ == "__main__":
    sys.exit(main())
