#!/usr/bin/env python3
"""Prints NAME=value for each assignment in a key file, one per line.

The file is read as data, never sourced, and decoded with utf-8-sig so a
BOM added by a text editor is dropped.
"""

import re
import sys

QUOTES = "\"'"


def lines(path):
    with open(path, "rb") as f:
        raw = f.read().decode("utf-8-sig", "replace")
    for line in raw.splitlines():
        m = re.match(r"\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)", line.strip())
        if not m:
            continue
        value = m.group(2).strip()
        if len(value) > 1 and value[0] == value[-1] and value[0] in QUOTES:
            value = value[1:-1]
        yield m.group(1) + "=" + value


if __name__ == "__main__":
    if len(sys.argv) > 1:
        try:
            for pair in lines(sys.argv[1]):
                print(pair)
        except OSError:
            pass
