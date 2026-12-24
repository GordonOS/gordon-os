#!/usr/bin/env python3
"""gen-clib.py -- the C task's kernel bindings, generated from one table.

A C task calls the kernel exactly as an assembly task does: a `jsr` to the
entry's address. Because the address is a constant, ca65 can give it a plain
symbol -- `.export _kPrintChar := $E003` -- and cc65 then compiles
`kPrintChar(c)` into that same `jsr`, with no wrapper in between (measured:
three bytes, and the absolute address is not picked up as a fixup by the GOS
output writer's relocation check, because the fixed address does not move with
the task page).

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
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_H = ROOT / "src/clib/include/gordonos.h"
OUT_S = ROOT / "src/clib/gos.s"
OUT_C = ROOT / "src/clib/libc.s"


# The shared parser is in tools/; importing it by path keeps gen-clib.py
# runnable from any working directory.
import sys as _sys
if str(Path(__file__).resolve().parent) not in _sys.path:
    _sys.path.insert(0, str(Path(__file__).resolve().parent))
import gordon_facts as _gf


def read(path):
    # newline="" so a Windows checkout does not change what is compared
    with path.open(encoding="utf-8", newline="") as fh:
        return fh.read()


def _facts(fn, *args, **kwargs):
    try:
        return fn(*args, **kwargs)
    except _gf.FactsError as exc:
        raise SystemExit("gen-clib: %s" % exc)


def parse_jumptable():
    """{kName: address}. Alias rows resolve through gordon_facts."""
    return _facts(_gf.jumptable_addresses, root=ROOT)


def parse_syscalls():
    return _facts(_gf.parse_syscalls, root=ROOT)


def parse_header_inc():
    """The LIB_* ids and the KF_* flag bits, from the ABI's own file."""
    return _facts(_gf.header_lib_and_kf, root=ROOT)


def parse_lib_rows():
    """{kName: LIB_*} for the call rows of every library."""
    return _facts(_gf.entry_to_library, root=ROOT)


def parse_spec():
    return _facts(_gf.gos_spec_rows, root=ROOT)


def parse_shims():
    """The `_name` symbols src/clib/shims.s exports."""
    return _facts(_gf.shim_exports, root=ROOT)


def parse_libc():
    """[(C symbol, kernel entry, lineno)] from src/clib/libc.spec."""
    rows = _facts(_gf.libc_spec_rows, root=ROOT)
    return [(r["symbol"], r["target"], r["lineno"]) for r in rows]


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
