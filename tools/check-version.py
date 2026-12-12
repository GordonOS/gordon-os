#!/usr/bin/env python3
"""check-version.py -- the version string, its width, and the docs that quote it.

The version is ONE constant, `VERSION` in src/kernel/kernel.inc, emitted as the
screencode string `osVersion` at $0AD9 and printed by the boot banner and by `ver`.
Two things can go wrong with it, and neither needs a toolchain to catch:

  * a different LENGTH moves every byte after `osVersion`. `osName`/`osVersion` are
    published (src/tasks/kernel-data.inc, read by the shell at fixed addresses) and
    the band around them is pinned by `.assert`s, so the string is fixed at 6
    characters -- `v1.0pr` = major.minor + a two-letter stage. src/main.asm asserts
    `osVersionEnd == $0AE0` for the same reason; this gate states the rule where a
    person editing the string will read it.
  * a doc that quotes the OLD string. The banner caption, the README badge, the
    shell's `ver` line and the changelog are four places the same fact is written
    down, so a bump that misses one leaves the docs contradicting the machine.

Usage:
    python3 tools/check-version.py            verify
    python3 tools/check-version.py --list     print the string and where it is quoted
"""

import io
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KERNEL_INC = os.path.join(ROOT, "src", "kernel", "kernel.inc")
DOCS = [
    ("README.md", True),
    ("tools/README.binaries.md", True),
    ("CHANGELOG.md", False),      # only its newest heading; the history keeps old strings
]

VERSION_RX = re.compile(r'\.const\s+VERSION\s*=\s*"([^"]*)"')
SHAPE_RX = re.compile(r"^v(\d+)\.(\d+)[a-z]{2}$")
#  A stale quote is the SAME major.minor with a different stage suffix (v1.0bt,
#  v1.0b1). Scoped that way it cannot mistake another project's version for ours --
#  "EhBASIC v2.22p5" and "GPL v2" are not this string.
QUOTED_RX = re.compile(r"v(\d+)\.(\d+)(?:[-.]?([A-Za-z0-9]+))?")
WIDTH = 6


def read(rel):
    with io.open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
        return fh.read()


def main():
    text = read("src/kernel/kernel.inc")
    found = VERSION_RX.findall(text)
    if len(found) != 1:
        print("check-version: expected exactly one `.const VERSION = \"...\"` in "
              "src/kernel/kernel.inc, found %d" % len(found))
        return 1
    version = found[0]
    stage = version[4:]

    if "--list" in sys.argv:
        print("version: %s  (%d characters, stage %r)" % (version, len(version), stage))
        for rel, _ in DOCS:
            n = read(rel).count(version)
            print("  quoted %2d time(s) in %s" % (n, rel))
        return 0

    problems = []
    if len(version) != WIDTH:
        problems.append(
            "%r is %d characters; it must be %d. osVersion is pinned at $0AD9 and the\n"
            "  label after it at $0AE0 (asserted in src/main.asm), so a different length\n"
            "  moves every published address after the boot strings. Use major.minor plus\n"
            "  a two-letter stage: v1.0pr (preview), v1.0rc (release candidate), v1.0ga."
            % (version, len(version), WIDTH))
    if not SHAPE_RX.match(version):
        problems.append("%r does not match v<major>.<minor><2-letter stage>" % version)

    for rel, whole_file in DOCS:
        body = read(rel)
        if whole_file:
            stale = sorted({m.group(0) for m in QUOTED_RX.finditer(body)
                            if "v%s.%s" % (m.group(1), m.group(2)) == version[:4]
                            and m.group(0) != version})
            if stale:
                problems.append("%s quotes %s, not %s" % (rel, ", ".join(stale), version))
            if version not in body:
                problems.append("%s never quotes the version %s" % (rel, version))
        else:
            headings = [l for l in body.split("\n") if l.startswith("## ")]
            if not headings:
                problems.append("%s has no `## ` release heading" % rel)
            elif version not in headings[0]:
                problems.append("%s: the newest release heading is %r -- it must carry %s"
                                % (rel, headings[0].strip(), version))

    if problems:
        print("check-version: FAILED for %s" % version)
        for p in problems:
            print("  " + p)
        return 1
    print("check-version: OK -- %s in the kernel, %d characters, every document agrees"
          % (version, len(version)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
