#!/usr/bin/env python3
"""Download the complete, version-pinned GNOME app set for offline assembly."""

import argparse
from pathlib import Path
import subprocess
import sys
import tempfile


def read_rows(path):
    return [line.split() for line in path.read_text().splitlines()
            if line.strip() and not line.lstrip().startswith("#")]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("versions", type=Path, help="two columns: gem ID and exact version")
    parser.add_argument("destination", type=Path, help="new directory for verified gems")
    parser.add_argument("--repository", required=True)
    parser.add_argument("--key", required=True, type=Path)
    parser.add_argument("--gem", required=True, type=Path)
    parser.add_argument("--gem-remote", required=True, type=Path)
    args = parser.parse_args()

    required = dict(read_rows(Path(__file__).with_name("core-gems.tsv")))
    rows = read_rows(args.versions)
    versions = dict(rows)
    if len(rows) != len(versions) or versions.keys() != required.keys():
        parser.error("version list must pin every core gem exactly once")
    if args.destination.exists():
        parser.error("destination must be a new directory")

    with tempfile.TemporaryDirectory(dir=args.destination.parent) as directory:
        staged = Path(directory) / "preloads"
        staged.mkdir()
        for app_id, version in versions.items():
            subprocess.run(
                [sys.executable, args.gem_remote, "--gem", args.gem.resolve(),
                 "--repository", args.repository, "--key", args.key,
                 "--download", staged / f"{app_id}.gem", app_id, version],
                check=True,
            )
        staged.rename(args.destination)


if __name__ == "__main__":
    main()
