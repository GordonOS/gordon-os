#!/usr/bin/env python3
"""gen-clib.py -- the C task's kernel bindings, generated from one table.

A C task calls the kernel exactly as an assembly task does: a `jsr` to the
entry's address. Because the address is a constant, ca65 can give it a plain
symbol -- `.export _kPrintChar := $E003` -- and cc65 then compiles
`kPrintChar(c)` into that same `jsr`, with no wrapper in between (measured:
three bytes, and the absolute address is not picked up as a fixup by the
three-link derivation, because it does not move between the links).

The inputs, and only these:

  src/kernel/jumptable.inc  every `k*` name and its address -- the API
  src/kernel/syscalls.inc   the SYS_* numbers
  src/main.asm              libEntryCount + libJumpLo/Hi: which `k*` is a call
                            row of which library (the same authority
                            check-lib-ids.ps1 guards)
  src/kernel/task-header.inc the LIB_* ids and the KF_* flag bits
  src/clib/gos.spec         the table: one row per entry
  src/clib/shims.s          the hand-written shims the spec's `shim` rows name
  src/clib/libc.spec        C library names bound to unbound library entries

and the outputs are src/clib/include/gordonos.h, src/clib/gos.s and
src/clib/libc.s.

  usage: gen-clib.py            write all three generated files
         gen-clib.py -Check     fail if a row is missing/unknown or stale

A spec row is

  <name>  <shape>  <lib>  <C declaration>

  shape  alias    the entry takes at most one 8-bit argument, in A, so cc65's
                  __fastcall__ rule puts the C argument where the kernel reads
                  it and no wrapper code is needed
         shim     anything else: the asm wrapper of that name in shims.s
         unbound  callable from C only through its own entry -- the reason
                  follows the shape on the same line
  lib    `-` for a resident entry, or the LIB_* name the entry belongs to.
         Checked against libJumpLo for a library call row.
"""

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JUMPS = ROOT / "src/kernel/jumptable.inc"
SYSCALLS = ROOT / "src/kernel/syscalls.inc"
HEADER_INC = ROOT / "src/kernel/task-header.inc"
MAIN_ASM = ROOT / "src/main.asm"
SPEC = ROOT / "src/clib/gos.spec"
SHIMS = ROOT / "src/clib/shims.s"
LIBC_SPEC = ROOT / "src/clib/libc.spec"
OUT_H = ROOT / "src/clib/include/gordonos.h"
OUT_S = ROOT / "src/clib/gos.s"
OUT_C = ROOT / "src/clib/libc.s"

SHAPES = ("alias", "shim", "unbound")


def read(path):
    # newline="" so a Windows checkout does not change what is compared
    with path.open(encoding="utf-8", newline="") as fh:
        return fh.read()


def parse_jumptable():
    """{kName: address}. An alias row (`kAllocBitmap = kAllocScreen`) follows
    its target, so both names resolve to one address."""
    text = read(JUMPS)
    raw = {}
    for m in re.finditer(r"^\.const\s+(k\w+)\s*=\s*(\$[0-9A-Fa-f]+|k\w+)", text, re.M):
        raw[m.group(1)] = m.group(2)
    out = {}

    def resolve(name, seen=()):
        if name in out:
            return out[name]
        if name not in raw or name in seen:
            return None
        v = raw[name]
        if v.startswith("$"):
            out[name] = int(v[1:], 16)
        else:
            t = resolve(v, seen + (name,))
            if t is None:
                return None
            out[name] = t
        return out[name]

    for n in raw:
        resolve(n)
    return out


def parse_syscalls():
    out = {}
    for m in re.finditer(r"^\.const\s+(SYS_\w+)\s*=\s*(\d+)", read(SYSCALLS), re.M):
        out[m.group(1)] = int(m.group(2))
    return out


def parse_header_inc():
    """The LIB_* ids and the KF_* flag bits, from the ABI's own file."""
    text = read(HEADER_INC)
    lib, kf = {}, {}
    for m in re.finditer(r"^\.const\s+(\w+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)", text, re.M):
        name, val = m.group(1), m.group(2)
        v = int(val[1:], 16) if val.startswith("$") else int(val)
        if name.startswith("LIB_") and name != "LIB_COUNT":
            lib[name] = v
        elif name.startswith("KF_"):
            kf[name] = v
    return lib, kf


def parse_lib_rows():
    """{kName: LIB_*} for the call rows of every library: libEntryCount gives
    the row counts in library-id order, libJumpLo the names in that order."""
    text = read(MAIN_ASM)
    counts = re.search(r"libEntryCount:\s*\n\s*\.byte ([0-9,\s]+)", text)
    lo = re.search(r"^libJumpLo:\n(.*?)^libJumpHi:", text, re.S | re.M)
    if not counts or not lo:
        raise SystemExit("gen-clib: libEntryCount/libJumpLo not found in src/main.asm")
    n = [int(x) for x in counts.group(1).split("//")[0].replace(",", " ").split()]
    names = re.findall(r"<(k\w+)", lo.group(1))
    if sum(n) != len(names):
        raise SystemExit("gen-clib: libEntryCount sums to %d but libJumpLo lists %d rows"
                         % (sum(n), len(names)))
    libnames = ["LIB_TIME", "LIB_FSWRITE", "LIB_GFX", "LIB_FP", "LIB_STRING", "LIB_SID",
                "LIB_IPC", "LIB_SPRITE", "LIB_MOUSE", "LIB_FSREAD", "LIB_JOY",
                "LIB_SCREEN", "LIB_SPRMULT", "LIB_OVERLAY", "LIB_STDIO"]
    out = {}
    i = 0
    for lib, cnt in zip(libnames, n):
        for _ in range(cnt):
            out[names[i]] = lib
            i += 1
    return out


def parse_spec():
    rows = []
    for lineno, line in enumerate(read(SPEC).splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split(None, 3)
        if len(parts) < 3:
            raise SystemExit("gen-clib: %s:%d: needs <name> <shape> <lib> [decl|reason]"
                             % (SPEC.name, lineno))
        name, shape, lib = parts[0], parts[1], parts[2]
        rest = parts[3].strip() if len(parts) > 3 else ""
        if shape not in SHAPES:
            raise SystemExit("gen-clib: %s:%d: shape '%s' is not one of %s"
                             % (SPEC.name, lineno, shape, "/".join(SHAPES)))
        if shape != "unbound" and not rest:
            raise SystemExit("gen-clib: %s:%d: %s needs a C declaration"
                             % (SPEC.name, lineno, name))
        rows.append(dict(name=name, shape=shape, lib=lib, rest=rest, lineno=lineno))
    return rows


def parse_shims():
    """The `_name` symbols src/clib/shims.s exports."""
    if not SHIMS.exists():
        return set()
    return set(re.findall(r"^\.export\s+(_k\w+)", read(SHIMS), re.M))


def parse_libc():
    """[(C symbol, kernel entry, lineno)] from src/clib/libc.spec."""
    rows = []
    for lineno, line in enumerate(read(LIBC_SPEC).splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split()
        if len(parts) != 2:
            raise SystemExit("gen-clib: %s:%d: needs <C symbol> <kernel entry>"
                             % (LIBC_SPEC.name, lineno))
        rows.append((parts[0], parts[1], lineno))
    return rows


def validate(rows, jumps, librows, shims):
    errs, warns = [], []
    seen = set()
    for r in rows:
        n = r["name"]
        if n in seen:
            errs.append("%s: two rows" % n)
        seen.add(n)
        if n not in jumps:
            errs.append("%s: not a kernel entry in jumptable.inc" % n)
        want = librows.get(n, "-")
        # `-` means "not stated": the library comes from libJumpLo, which is the
        # authority. A stated library is a confirmation and must agree.
        if r["lib"] != "-" and r["lib"] != want:
            errs.append("%s: spec says library %s, libJumpLo says %s" % (n, r["lib"], want))
        if r["shape"] == "alias" and ("_" + n) in shims:
            errs.append("%s: alias row but shims.s defines _%s" % (n, n))
        if r["shape"] == "shim" and ("_" + n) not in shims:
            errs.append("%s: shim row but shims.s does not export _%s" % (n, n))
    for n in jumps:
        if n not in seen:
            errs.append("%s: kernel entry with no row in gos.spec" % n)
    for sym in shims:
        if sym[1:] not in seen:
            errs.append("%s: shims.s exports it but gos.spec has no row" % sym)
    unbound = [r["name"] for r in rows if r["shape"] == "unbound"]
    return errs, warns, unbound


def validate_libc(libc, jumps, rows, librows):
    errs = []
    specs = {r["name"]: r for r in rows}
    seen = set()
    for sym, target, lineno in libc:
        if not sym.startswith("_"):
            errs.append("%s:%d: C symbol %s needs a leading underscore"
                        % (LIBC_SPEC.name, lineno, sym))
        if sym in seen:
            errs.append("%s:%d: two bindings for %s" % (LIBC_SPEC.name, lineno, sym))
        seen.add(sym)
        if target not in jumps:
            errs.append("%s:%d: %s is not a kernel entry in jumptable.inc"
                        % (LIBC_SPEC.name, lineno, target))
        elif target not in librows:
            errs.append("%s:%d: %s is not a library call row"
                        % (LIBC_SPEC.name, lineno, target))
        elif target in specs and specs[target]["shape"] != "unbound":
            errs.append("%s:%d: %s is %s in gos.spec, not unbound"
                        % (LIBC_SPEC.name, lineno, target, specs[target]["shape"]))
    return errs


def emit_asm(rows, jumps):
    out = [
        "; ==========================================",
        ";  gos.s -- GENERATED by tools/gen-clib.py from src/clib/gos.spec.",
        ";           Do not edit: change the spec and regenerate.",
        "; ==========================================",
        ";  Every kernel entry is an absolute symbol: cc65 compiles a call to",
        ";  kPrintChar into `jsr _kPrintChar`, which the linker resolves to the",
        ";  entry's address -- the same instruction an assembly task writes, with",
        ";  no wrapper code in between.",
        ";",
        ";  `_gos_<name>` is the same entry under a second name for a shim in",
        ";  src/clib/shims.s to jump to, because a shim row's own C name is the",
        ";  wrapper.",
        "",
    ]
    for r in rows:
        out.append(".export _gos_%s := $%04X" % (r["name"], jumps[r["name"]]))
    out.append("")
    for r in rows:
        if r["shape"] != "alias":
            continue
        out.append(".export _%s := $%04X" % (r["name"], jumps[r["name"]]))
    out.append("")
    return "\n".join(out)


def emit_libc(libc, jumps):
    out = [
        "; ==========================================",
        ";  libc.s -- GENERATED by tools/gen-clib.py from src/clib/libc.spec.",
        ";           Do not edit: change the spec and regenerate.",
        "; ==========================================",
        ";  C library names bound to shared runtime library entries. Each is an",
        ";  absolute symbol, so a C call enters the kernel's library stub directly.",
        "",
    ]
    for sym, target, _ in libc:
        out.append(".export %s := $%04X" % (sym, jumps[target]))
    out.append("")
    return "\n".join(out)


def emit_header(rows, jumps, syscalls, libs, kf):
    out = [
        "/* gordonos.h -- GENERATED by tools/gen-clib.py from src/clib/gos.spec.",
        " *               Do not edit: change the spec and regenerate.",
        " *",
        " * Every name here is the kernel's own entry point: a C task calls the",
        " * kernel exactly as an assembly task does (docs/c.md).",
        " */",
        "#ifndef GORDONOS_H",
        "#define GORDONOS_H",
        "",
        "#include <gordonos_extra.h>",
        "",
        "/* --- syscalls (src/kernel/syscalls.inc) --- */",
    ]
    for name in sorted(syscalls, key=lambda n: syscalls[n]):
        out.append("#define %-18s %d" % (name, syscalls[name]))
    out += ["", "/* --- library ids and task-header flags (src/kernel/task-header.inc) --- */"]
    for name in sorted(libs, key=lambda n: libs[n]):
        out.append("#define %-18s %d" % (name, libs[name]))
    for name in sorted(kf):
        out.append("#define %-18s 0x%02X" % (name, kf[name]))

    for shape, title in (("alias", "one 8-bit argument in A, or none"),
                         ("shim", "a shim in src/clib/shims.s")):
        out += ["", "/* --- %s --- */" % title]
        for r in rows:
            if r["shape"] == shape:
                out.append(r["rest"])
    out += ["", "#endif /* GORDONOS_H */", ""]
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-Check", action="store_true",
                    help="verify the tree; write nothing")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    jumps = parse_jumptable()
    syscalls = parse_syscalls()
    libs, kf = parse_header_inc()
    librows = parse_lib_rows()
    rows = parse_spec()
    shims = parse_shims()
    libc = parse_libc()

    errs, warns, unbound = validate(rows, jumps, librows, shims)
    errs += validate_libc(libc, jumps, rows, librows)

    asm = emit_asm(rows, jumps)
    hdr = emit_header(rows, jumps, syscalls, libs, kf)
    libc_asm = emit_libc(libc, jumps)

    if args.Check:
        for path, want in ((OUT_S, asm), (OUT_H, hdr), (OUT_C, libc_asm)):
            disk = read(path) if path.exists() else ""
            if disk.replace("\r\n", "\n") != want.replace("\r\n", "\n"):
                errs.append("%s is stale -- run tools/gen-clib.py" % path.relative_to(ROOT))

    if errs:
        for e in errs:
            print("FAIL  %s" % e, file=sys.stderr)
        print("\ngen-clib: %d problem(s)" % len(errs), file=sys.stderr)
        return 1

    aliases = sum(1 for r in rows if r["shape"] == "alias")
    shimrows = sum(1 for r in rows if r["shape"] == "shim")
    if not args.Check:
        OUT_H.parent.mkdir(parents=True, exist_ok=True)
        OUT_S.write_bytes(asm.encode("utf-8"))
        OUT_H.write_bytes(hdr.encode("utf-8"))
        OUT_C.write_bytes(libc_asm.encode("utf-8"))

    print("gen-clib: %d kernel entries, %d syscalls -- %d alias, %d shim, %d unbound"
          % (len(rows), len(syscalls), aliases, shimrows, len(unbound)))
    print("gen-clib: %d libc bindings" % len(libc))
    if unbound and (args.verbose or not args.Check):
        print("  unbound: %s" % ", ".join(unbound))
    return 0


if __name__ == "__main__":
    sys.exit(main())
