#!/usr/bin/env python3
"""gordon_facts.py -- one parser for GordonOS's authoritative kernel sources.

Several host tools need the same facts from the same files:

  src/kernel/jumptable.inc    kernel entry names, addresses and aliases
  src/kernel/syscalls.inc     SYS_* numbers
  src/kernel/task-header.inc header constants, TASK_ABI, LIB_* ids and KF_* bits
  src/main.asm                library names/order, entry counts and call rows
  src/clib/gos.spec           C binding rows
  src/clib/libc.spec          C-name -> shared-library entry bindings
  src/clib/shims.s            exported shim symbols
  tools/tasks.json            task/library manifest

The build scripts remain the authority for the build itself; this module is the
shared reader for Python tools and tests, so a table is parsed once instead of
having subtly different regular expressions in each consumer.

Parsers accept either text (for unit tests and synthetic malformed inputs) or a
root directory from which the default file is read. Malformed structural data
raises FactsError; tools convert that to their own command-line diagnostic.
"""

from dataclasses import dataclass
from pathlib import Path
import json
import re
import sys


ROOT = Path(__file__).resolve().parent.parent

JUMPTABLE = Path("src/kernel/jumptable.inc")
SYSCALLS = Path("src/kernel/syscalls.inc")
HEADER_INC = Path("src/kernel/task-header.inc")
MAIN_ASM = Path("src/main.asm")
GOS_SPEC = Path("src/clib/gos.spec")
LIBC_SPEC = Path("src/clib/libc.spec")
SHIMS = Path("src/clib/shims.s")
MANIFEST = Path("tools/tasks.json")

SHAPES = ("alias", "shim", "unbound")


class FactsError(ValueError):
    """A source table is malformed or contradicts another table."""


def _root_path(root, rel):
    return (Path(root) if root is not None else ROOT) / rel


def _text(root, rel, text):
    if text is not None:
        return text.replace("\r\n", "\n").replace("\r", "\n")
    path = _root_path(root, rel)
    try:
        raw = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise FactsError("cannot read %s: %s" % (path, exc))
    return raw.replace("\r\n", "\n").replace("\r", "\n")


def parse_jumptable(text=None, root=None):
    """Ordered {name: {name, value, address, alias}} from jumptable.inc.

    Alias rows (`kFoo = kBar`) resolve to their target's address. Duplicate
    names, unresolved aliases and alias cycles are errors.
    """
    src = _text(root, JUMPTABLE, text)
    raw = {}
    for m in re.finditer(r"^\.const\s+(k\w+)\s*=\s*(\$[0-9A-Fa-f]+|k\w+)", src, re.M):
        name, value = m.group(1), m.group(2)
        if name in raw:
            raise FactsError("jumptable.inc: duplicate entry %s" % name)
        raw[name] = value
    if not raw:
        raise FactsError("jumptable.inc: no k* entries found")

    resolved = {}

    def resolve(name, seen):
        if name in resolved:
            return resolved[name]
        if name in seen:
            raise FactsError("jumptable.inc: alias cycle: %s" % " -> ".join(seen + (name,)))
        if name not in raw:
            raise FactsError("jumptable.inc: unresolved alias target %s" % name)
        value = raw[name]
        if value.startswith("$"):
            addr = int(value[1:], 16)
        else:
            addr = resolve(value, seen + (name,))
        resolved[name] = addr
        return addr

    out = {}
    for name, value in raw.items():
        addr = resolve(name, ())
        out[name] = {
            "name": name,
            "value": value,
            "address": addr,
            "alias": value if not value.startswith("$") else None,
        }
    return out


def jumptable_addresses(text=None, root=None):
    """{kName: int address}, with aliases resolved."""
    return {name: rec["address"]
            for name, rec in parse_jumptable(text, root=root).items()}


def parse_syscalls(text=None, root=None):
    """{SYS_*: int} from syscalls.inc."""
    src = _text(root, SYSCALLS, text)
    out = {}
    for m in re.finditer(r"^\.const\s+(SYS_\w+)\s*=\s*(\d+)", src, re.M):
        name, val = m.group(1), int(m.group(2))
        if name in out:
            raise FactsError("syscalls.inc: duplicate syscall %s" % name)
        out[name] = val
    if not out:
        raise FactsError("syscalls.inc: no SYS_* constants found")
    return out


def parse_numeric_consts(text):
    """Numeric `.const NAME = value` definitions in an assembler include."""
    out = {}
    for m in re.finditer(r"^\.const\s+([A-Z0-9_]+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)",
                         text, re.M):
        name, raw = m.group(1), m.group(2)
        if name in out:
            raise FactsError("duplicate numeric constant %s" % name)
        out[name] = int(raw[1:], 16) if raw.startswith("$") else int(raw)
    return out


def numeric_consts_file(path):
    """Parse a specific assembler file by path (e.g. kernel.inc or task-header.inc)."""
    p = Path(path)
    if not p.is_absolute() and not p.exists():
        p = ROOT / p
    try:
        raw = p.read_text(encoding="utf-8")
    except OSError as exc:
        raise FactsError("cannot read %s: %s" % (p, exc))
    return parse_numeric_consts(raw.replace("\r\n", "\n").replace("\r", "\n"))


def header_consts(text=None, root=None):
    """All numeric constants from task-header.inc."""
    return parse_numeric_consts(_text(root, HEADER_INC, text))


def header_lib_and_kf(text=None, root=None):
    """(LIB_* ids excluding LIB_COUNT, KF_* flag bits) from task-header.inc."""
    consts = header_consts(text, root=root)
    lib, kf = {}, {}
    for name, value in consts.items():
        if name.startswith("LIB_") and name != "LIB_COUNT":
            lib[name] = value
        elif name.startswith("KF_"):
            kf[name] = value
    return lib, kf


def lib_ids(text=None, root=None):
    """{LIB_*: id} from task-header.inc, validated as a contiguous 0..n-1 set."""
    consts = header_consts(text, root=root)
    ids = {name: value for name, value in consts.items()
           if name.startswith("LIB_") and name != "LIB_COUNT"}
    count = consts.get("LIB_COUNT")
    if not ids:
        raise FactsError("task-header.inc: no LIB_* ids found")
    if count is None or count != len(ids) or sorted(ids.values()) != list(range(count)):
        raise FactsError("task-header.inc: LIB_* ids do not form 0..LIB_COUNT-1")
    return ids


@dataclass(frozen=True)
class LibCallRow:
    index: int
    entry: str
    library: str
    address: int = None


@dataclass(frozen=True)
class LibTables:
    """Library descriptor order and call rows from src/main.asm."""

    names: tuple
    entry_counts: tuple
    eager: tuple
    call_rows: tuple

    @property
    def entry_to_library(self):
        return {row.entry: row.library for row in self.call_rows}

    @property
    def library_entries(self):
        return {name: tuple(row.entry for row in self.call_rows
                            if row.library == name)
                for name in self.names}


def _parse_byte_list(src, label):
    m = re.search(r"^%s:[ \t]*\n((?:[ \t]*\.byte[^\n]*\n)+)" % re.escape(label),
                  src, re.M)
    if not m:
        raise FactsError("main.asm: %s table not found" % label)
    vals = []
    for line in m.group(1).splitlines():
        line = line.split("//", 1)[0]
        vals += [int(x) for x in re.findall(r"\d+", line)]
    if not vals:
        raise FactsError("main.asm: %s table is empty" % label)
    return vals


def lib_tables(text=None, root=None):
    """Library name order, entry counts, eager flags and call rows from main.asm."""
    src = _text(root, MAIN_ASM, text)
    m = re.search(r"^libNameLo:\s*\n(.*?)^libNameHi:", src, re.S | re.M)
    if not m:
        raise FactsError("main.asm: libNameLo/libNameHi block not found")
    kernel_names = re.findall(r"<libName(\w+)", m.group(1))
    names = tuple("LIB_" + n.upper() for n in kernel_names)
    if not names:
        raise FactsError("main.asm: libNameLo block has no library names")
    counts = tuple(_parse_byte_list(src, "libEntryCount"))
    eager = tuple(_parse_byte_list(src, "libEager"))
    if len(counts) != len(names):
        raise FactsError("main.asm: libEntryCount has %d values for %d libraries"
                         % (len(counts), len(names)))
    if len(eager) != len(names):
        raise FactsError("main.asm: libEager has %d values for %d libraries"
                         % (len(eager), len(names)))
    m = re.search(r"^libJumpLo:\s*\n(.*?)^libJumpHi:", src, re.S | re.M)
    if not m:
        raise FactsError("main.asm: libJumpLo/libJumpHi block not found")
    rows = re.findall(r"<([A-Za-z_]\w*)", m.group(1))
    if sum(counts) != len(rows):
        raise FactsError("main.asm: libEntryCount sums to %d but libJumpLo has %d rows"
                         % (sum(counts), len(rows)))
    call_rows = []
    i = 0
    for lib, cnt in zip(names, counts):
        for _ in range(cnt):
            call_rows.append(LibCallRow(i, rows[i], lib))
            i += 1
    return LibTables(names=names, entry_counts=counts, eager=eager,
                     call_rows=tuple(call_rows))


def entry_to_library(text=None, root=None):
    """{kernel entry name: LIB_*} for every library call row."""
    return lib_tables(text, root=root).entry_to_library


def gos_spec_rows(text=None, root=None):
    """Rows from src/clib/gos.spec as dicts (name, shape, lib, rest, lineno)."""
    src = _text(root, GOS_SPEC, text)
    rows = []
    for lineno, line in enumerate(src.splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split(None, 3)
        if len(parts) < 3:
            raise FactsError("gos.spec:%d: needs <name> <shape> <lib> [decl|reason]"
                             % lineno)
        name, shape, lib = parts[0], parts[1], parts[2]
        rest = parts[3].strip() if len(parts) > 3 else ""
        if shape not in SHAPES:
            raise FactsError("gos.spec:%d: shape '%s' is not one of %s"
                             % (lineno, shape, "/".join(SHAPES)))
        if shape != "unbound" and not rest:
            raise FactsError("gos.spec:%d: %s needs a C declaration" % (lineno, name))
        rows.append({"name": name, "shape": shape, "lib": lib,
                     "rest": rest, "lineno": lineno})
    if not rows:
        raise FactsError("gos.spec: no binding rows found")
    return rows


def libc_spec_rows(text=None, root=None):
    """Rows from src/clib/libc.spec as dicts (symbol, target, lineno)."""
    src = _text(root, LIBC_SPEC, text)
    rows = []
    for lineno, line in enumerate(src.splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split()
        if len(parts) != 2:
            raise FactsError("libc.spec:%d: needs <C symbol> <kernel entry>"
                             % lineno)
        rows.append({"symbol": parts[0], "target": parts[1], "lineno": lineno})
    return rows


def libc_bindings(text=None, root=None):
    """{C symbol: kernel entry} from libc.spec, rejecting duplicate symbols."""
    out = {}
    for row in libc_spec_rows(text, root=root):
        if row["symbol"] in out:
            raise FactsError("libc.spec:%d: two bindings for %s"
                             % (row["lineno"], row["symbol"]))
        out[row["symbol"]] = row["target"]
    return out


def shim_exports(text=None, root=None):
    """The `_k*` symbols exported by shims.s."""
    if text is None:
        p = _root_path(root, SHIMS)
        if not p.exists():
            return set()
        src = _text(root, SHIMS, None)
    else:
        src = _text(root, SHIMS, text)
    return set(re.findall(r"^\.export\s+(_k\w+)", src, re.M))


def manifest_tasks(text=None, root=None):
    """Task/library entries from tools/tasks.json (the list, not the wrapper)."""
    src = _text(root, MANIFEST, text)
    try:
        data = json.loads(src)
    except ValueError as exc:
        raise FactsError("tasks.json: invalid JSON: %s" % exc)
    items = data.get("tasks") if isinstance(data, dict) else data
    if not isinstance(items, list):
        raise FactsError("tasks.json: no tasks list")
    for i, entry in enumerate(items):
        if not isinstance(entry, dict) or not entry.get("name"):
            raise FactsError("tasks.json: entry %d has no name" % i)
    return items


def facts_view(root=None):
    """The compact JSON view shared with PowerShell gates and other tools."""
    tables = lib_tables(root=root)
    ids = lib_ids(root=root)
    hconsts = header_consts(root=root)
    main_path = _root_path(root, MAIN_ASM)
    mconsts = numeric_consts_file(main_path)
    jt = parse_jumptable(root=root)
    return {
        "lib_ids": ids,
        "lib_count": hconsts.get("LIB_COUNT"),
        "lib_names": list(tables.names),
        "entry_counts": list(tables.entry_counts),
        "eager": list(tables.eager),
        "call_rows": [{"index": r.index, "entry": r.entry,
                       "library": r.library} for r in tables.call_rows],
        "header_consts": hconsts,
        "main_consts": mconsts,
        "jumptable": {name: {"address": "%04X" % rec["address"],
                             "alias": rec["alias"]}
                      for name, rec in jt.items()},
    }


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--emit-json", metavar="PATH",
                    help="write the compact facts view JSON to PATH")
    ap.add_argument("--stdout-json", action="store_true",
                    help="print the compact facts view JSON to stdout")
    args = ap.parse_args()
    try:
        data = facts_view()
    except FactsError as exc:
        sys.exit("gordon_facts: %s" % exc)
    text = json.dumps(data, indent=2, sort_keys=True) + "\n"
    if args.emit_json:
        Path(args.emit_json).write_text(text, encoding="utf-8")
    if args.stdout_json or not args.emit_json:
        sys.stdout.write(text)
