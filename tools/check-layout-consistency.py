#!/usr/bin/env python3
"""check-layout-consistency.py -- cross-check duplicated fixed addresses.

Sources still spell a few kernel addresses in more than one place because they
are assembled by different tools (KickAssembler's task/library pass, ca65's C
runtime pass, and Python tools/tests).  Those copies are ABI contracts; this gate
compares them with the built kernel symbol map and the authoritative tables so a
moved kernel label cannot leave a stale copy behind:

  * every numeric `$` constant in src/tasks/kernel-data.inc against a
    build/main.sym label (with the small alias map for task-facing names whose
    kernel label has a different spelling, such as frameCount -> sprFrameCount);
  * every direct entry in src/kernel/jumptable.inc against its label in
    build/main.sym (aliases are checked against their target);
  * the named fixed kernel addresses assigned by src/clib/*.s (kPtr, kArg,
    dataPtr, ...) against build/main.sym;
  * the generated src/clib/include/gordonos.h LIB_*/KF_* constants against
    src/kernel/task-header.inc;
  * src/clib/libc.s absolute exports against libc.spec + jumptable.inc.

Usage: python tools/check-layout-consistency.py [--sym build/main.sym]
"""

import argparse
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
if str(ROOT / "tools") not in sys.path:
    sys.path.insert(0, str(ROOT / "tools"))
import gordon_facts as gf

SYM = ROOT / "build" / "main.sym"
KERNEL_DATA = ROOT / "src" / "tasks" / "kernel-data.inc"
CLIB = ROOT / "src" / "clib"

# Task-facing names whose kernel label has another spelling, or points into an
# instruction's operand.  The offset is added to the kernel label address.
ALIASES = {
    "keybRepeatPatch": ("keybRepeatLda", 1),   # operand byte of lda #KEYB_REPEAT
    "keybInitialPatch": ("keybInitialLda", 1), # operand byte of lda #KEYB_INITIAL
    "sprShadow": ("sprShReg", 0),
    "frameCount": ("sprFrameCount", 0),
    "sidFlag": ("sidFlagByte", 0),
    "FONT_REC_LO": ("fontRecLo", 0),
    "FONT_REC_MID": ("fontRecMid", 0),
    "FONT_REC_HI": ("fontRecHi", 0),
}

# Named kernel-address constants assigned directly in C runtime assembly.
CLIB_ADDR_RE = re.compile(
    r"^\s*(kPtr|srcPtr|kArg|dataPtr|spawnPtr|taskParent|"
    r"reuFsPtr|reuFsRemain|reuFsName)\s*=\s*\$([0-9A-Fa-f]+)\b", re.M)


def parse_sym(path):
    out = {}
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise SystemExit("layout-consistency: cannot read %s (%s) -- run the kernel build"
                         % (path, exc))
    for line in text.splitlines():
        m = re.match(r"\.label\s+(\w+)\s*=\s*\$([0-9A-Fa-f]+)\s*$", line.strip())
        if m:
            out[m.group(1)] = int(m.group(2), 16)
    if not out:
        raise SystemExit("layout-consistency: no labels in %s -- run the kernel build"
                         % path)
    return out


def check_kernel_data(syms, errors):
    text = KERNEL_DATA.read_text(encoding="utf-8")
    count = 0
    for lineno, line in enumerate(text.splitlines(), 1):
        m = re.match(r"\s*\.const\s+(\w+)\s*=\s*\$([0-9A-Fa-f]+)\b", line)
        if not m:
            continue
        name, value = m.group(1), int(m.group(2), 16)
        count += 1
        if name in syms:
            expected = syms[name]
        elif name in ALIASES:
            target, off = ALIASES[name]
            if target not in syms:
                errors.append("kernel-data.inc:%d: %s alias target %s is not in main.sym"
                              % (lineno, name, target))
                continue
            expected = syms[target] + off
        else:
            errors.append("kernel-data.inc:%d: %s has no main.sym label or known alias"
                          % (lineno, name))
            continue
        if value != expected:
            errors.append("kernel-data.inc:%d: %s is $%04X, main.sym says $%04X"
                          % (lineno, name, value, expected))
    return count


def check_jumptable(syms, errors):
    jumps = gf.parse_jumptable(root=ROOT)
    count = 0
    for name, rec in jumps.items():
        if rec["alias"]:
            target = rec["alias"]
            if target not in jumps:
                errors.append("jumptable.inc: %s aliases unknown %s" % (name, target))
            if jumps[target]["address"] != rec["address"]:
                errors.append("jumptable.inc: %s does not resolve to %s"
                              % (name, target))
            continue
        count += 1
        if name not in syms:
            errors.append("jumptable.inc: %s has no label in main.sym" % name)
        elif syms[name] != rec["address"]:
            errors.append("jumptable.inc: %s is $%04X, main.sym says $%04X"
                          % (name, rec["address"], syms[name]))
    return count


def check_clib_addresses(syms, errors):
    count = 0
    for path in sorted(CLIB.glob("*.s")):
        text = path.read_text(encoding="utf-8")
        for lineno, line in enumerate(text.splitlines(), 1):
            m = CLIB_ADDR_RE.match(line)
            if not m:
                continue
            name, value = m.group(1), int(m.group(2), 16)
            count += 1
            if name not in syms:
                errors.append("%s:%d: %s has no label in main.sym"
                              % (path.relative_to(ROOT), lineno, name))
            elif syms[name] != value:
                errors.append("%s:%d: %s is $%04X, main.sym says $%04X"
                              % (path.relative_to(ROOT), lineno, name,
                                 value, syms[name]))
    return count


def check_generated_header(errors):
    libs, kf = gf.header_lib_and_kf(root=ROOT)
    hdr = ROOT / "src" / "clib" / "include" / "gordonos.h"
    text = hdr.read_text(encoding="utf-8")
    seen = {}
    for m in re.finditer(r"^#define\s+(LIB_\w+|KF_\w+)\s+(0x[0-9A-Fa-f]+|\d+)$",
                         text, re.M):
        seen[m.group(1)] = int(m.group(2), 0)
    want = dict(libs)
    want.update(kf)
    for name, value in sorted(want.items()):
        if name not in seen:
            errors.append("gordonos.h: missing %s (task-header.inc says %d)"
                          % (name, value))
        elif seen[name] != value:
            errors.append("gordonos.h: %s is %d, task-header.inc says %d"
                          % (name, seen[name], value))
    for name in sorted(set(seen) - set(want)):
        errors.append("gordonos.h: %s is not in task-header.inc" % name)
    return len(want)


def check_libc_exports(syms, errors):
    jumps = gf.jumptable_addresses(root=ROOT)
    bindings = gf.libc_bindings(root=ROOT)
    path = CLIB / "libc.s"
    if not path.exists():
        errors.append("libc.s is missing -- run tools/gen-clib.py")
        return 0
    exports = {}
    for m in re.finditer(r"^\.export\s+(\w+)\s*:=\s*\$([0-9A-Fa-f]+)\s*$",
                         path.read_text(encoding="utf-8"), re.M):
        exports[m.group(1)] = int(m.group(2), 16)
    for sym, target in sorted(bindings.items()):
        if target not in jumps:
            errors.append("libc.spec: %s target %s is not in jumptable.inc"
                          % (sym, target))
            continue
        if sym not in exports:
            errors.append("libc.s: missing binding %s" % sym)
        elif exports[sym] != jumps[target]:
            errors.append("libc.s: %s is $%04X, %s is $%04X"
                          % (sym, exports[sym], target, jumps[target]))
    for sym in sorted(set(exports) - set(bindings)):
        errors.append("libc.s: unexpected absolute export %s" % sym)
    return len(bindings)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sym", default=str(SYM))
    args = ap.parse_args()
    try:
        syms = parse_sym(pathlib.Path(args.sym))
    except gf.FactsError as exc:
        raise SystemExit("layout-consistency: %s" % exc)
    errors = []
    try:
        shared = check_kernel_data(syms, errors)
        jumps = check_jumptable(syms, errors)
        clib = check_clib_addresses(syms, errors)
        header = check_generated_header(errors)
        libc = check_libc_exports(syms, errors)
    except gf.FactsError as exc:
        raise SystemExit("layout-consistency: %s" % exc)
    if errors:
        for e in errors:
            print("FAIL  " + e)
        print("layout-consistency: %d violation(s)" % len(errors))
        return 1
    print("layout-consistency: OK -- %d task-facing constants, %d jump-table entries, "
          "%d C-runtime constants, %d header definitions, %d libc exports"
          % (shared, jumps, clib, header, libc))
    return 0


if __name__ == "__main__":
    sys.exit(main())
