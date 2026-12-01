#!/usr/bin/env python3
"""Check that the deployment pins exactly the supported core GNOME gems."""

from pathlib import Path
import re
import sys


def rows(path):
    return [line.split() for line in path.read_text().splitlines()
            if line.strip() and not line.lstrip().startswith("#")]


required = dict(rows(Path(__file__).with_name("core-gems.tsv")))
pins = rows(Path(sys.argv[1]))
if any(len(row) != 2 or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._+-]*", row[1])
       for row in pins):
    sys.exit("expected a gem ID and an exact version on each line")
if len(pins) != len(required) or dict(pins).keys() != required.keys():
    sys.exit("pin every core GNOME gem exactly once")
