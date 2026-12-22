"""py65: each C demo's header libMask is the set of libraries its link calls.

cc-build.py derives the mask from the linker map's imports: a program that reaches
one library entry carries that library's bit (and only the libraries it reaches).
The demos are built with no declared `libraries` list, so the masks in tasks-out are
the derived ones. Every library GordonOS offers is covered by at least one demo.

Usage: python tests/py65/c_libmask.py [root]
"""
import os
import re
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def libs():
    out = {}
    text = open(os.path.join(ROOT, "src", "kernel", "task-header.inc"), encoding="utf-8").read()
    count = int(re.search(r"^\.const\s+LIB_COUNT\s*=\s*(\d+)", text, re.M).group(1))
    for m in re.finditer(r"^\.const\s+LIB_([A-Z0-9_]+)\s*=\s*(\d+)", text, re.M):
        if int(m.group(2)) < count:
            out[m.group(1)] = 1 << int(m.group(2))
    return out


LIB = libs()

# Each demo is expected to carry exactly these bits. A .com always carries
# LIB_SCREEN for the shell's shared screen (start.c calls kShareScreen); a .tsk
# uses the resident kAllocScreen/kSwitchView and carries LIB_SCREEN only when it
# calls a screen-library entry itself.
EXPECT = {
    "hello":   ["SCREEN", "STDIO"],
    "ctsk":    ["STDIO"],
    "cstring": ["SCREEN", "STRING", "STDIO"],
    "ctime":   ["SCREEN", "TIME", "STDIO"],
    "cscreen": ["SCREEN", "STDIO"],
    "cfs":     ["SCREEN", "FSREAD", "FSWRITE", "STDIO"],
    "cvol":    ["SCREEN", "STDIO"],
    "cgfx":    ["GFX", "STDIO"],
    "cfp":     ["SCREEN", "FP", "STDIO"],
    "csid":    ["SCREEN", "SID", "STDIO"],
    "cipc":    ["SCREEN", "IPC", "STDIO"],
    "cmouse":  ["SCREEN", "MOUSE", "STDIO"],
    "cjoy":    ["SCREEN", "JOY", "STDIO"],
    "cspr":    ["SPRITE", "STDIO"],
    "csprm":   ["SPRITE", "SPRMULT", "STDIO"],
    "csprdm1": ["SPRITE", "STDIO"],
    "csprdm2": ["SPRITE", "STDIO"],
    "covl":    ["SCREEN", "OVERLAY", "STDIO"],
    "cthread": ["SCREEN", "STDIO"],
}

seen = 0
for name, want in sorted(EXPECT.items()):
    path = os.path.join(ROOT, "tasks-out", name + ".bin")
    if not os.path.exists(path):
        check("%s is built" % name, False, path)
        continue
    hdr = open(path, "rb").read(256)
    mask = struct.unpack_from("<H", hdr, 10)[0]
    want_mask = 0
    for lib in want:
        want_mask |= LIB[lib]
    check("%-8s libMask = %s" % (name, "+".join(want) or "none"),
          mask == want_mask,
          "got %02X want %02X" % (mask, want_mask))
    seen |= mask

all_libs = 0
for bit in LIB.values():
    all_libs |= bit
check("every library GordonOS offers has a C demo that carries its bit",
      seen == all_libs, "seen %04X all %04X" % (seen, all_libs))

check("the manifest declares no `libraries` list for a C task, so the masks are derived",
      '"libraries"' not in open(os.path.join(ROOT, "tools", "tasks.json"),
                                encoding="utf-8").read())

print("FAILS:", fails)
sys.exit(1 if fails else 0)
