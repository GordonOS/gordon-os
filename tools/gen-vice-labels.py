#!/usr/bin/env python3
"""gen-vice-labels.py -- the kernel's labels as a VICE monitor command file.

Reads build/main.sym (KickAssembler's symbol file, written by every kernel build
route) and writes build-labels/gordon-os.vs: one `al C:<address> .<label>` command
per label. VICE runs it at start-up when launched with
`-moncommands build-labels/gordon-os.vs` (tools/launch-vice.ps1 and the VS Code
launch configurations do), so the monitor shows `switchTask` instead of a bare
address and takes `break .switchTask`.

It is not in build/: VS64 cleans and rebuilds build/ with its own rules, which do
not run this script, and a launch that starts VICE after such a rebuild would name a
file that is gone -- VICE then never serves its monitor and the launch cannot connect.

The file ends with `x`: VICE runs `-moncommands` inside its monitor and stays
there until told to leave, which would hold the machine stopped at start-up and
keep a remote monitor from being served.

Only `.label` lines are used: they are addresses. `.const` values are numbers that
merely look like addresses, and naming $0004 `ZP_BASE` would mislabel every
disassembly that touches zero page.

Usage:
    python tools/gen-vice-labels.py [build/main.sym] [build-labels/gordon-os.vs]
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SYM = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "main.sym")
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "build-labels", "gordon-os.vs")

LABEL = re.compile(r"^\s*\.label\s+([A-Za-z_]\w*)\s*=\s*\$([0-9A-Fa-f]+)\s*$")


def main():
    if not os.path.isfile(SYM):
        sys.exit("gen-vice-labels: %s is missing -- build the kernel first" % SYM)
    labels = {}
    with open(SYM, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            m = LABEL.match(line)
            if m:
                addr = int(m.group(2), 16)
                if addr <= 0xFFFF:
                    labels.setdefault(m.group(1), addr)
    if not labels:
        sys.exit("gen-vice-labels: no .label lines in %s" % SYM)
    out = ["al C:%04x .%s" % (addr, name) for name, addr in sorted(labels.items(), key=lambda kv: (kv[1], kv[0]))]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="ascii", newline="\n") as fh:
        fh.write("\n".join(out + ["x"]) + "\n")
    print("gen-vice-labels: wrote %d labels to %s" % (len(out), os.path.relpath(OUT, ROOT)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
