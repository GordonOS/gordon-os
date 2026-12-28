"""Host ABI/entry-table invariants over every built task and library binary.

This is the generated-file drift guard: it checks the built bytes against the
authoritative tables in src/kernel and tools/tasks.json without running the
kernel. A successful demo can hide a misordered entry table or a stale libMask;
these structural checks cannot.

Usage: python tests/py65/abi_invariants.py [root]
"""
import json
import os
import re
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import gordon_facts as gf  # noqa: E402
from py65prolog import to_screen  # noqa: E402

OUT = os.path.join(ROOT, "tasks-out")
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def parse_num(v):
    if isinstance(v, int):
        return v
    if isinstance(v, str) and v.startswith("$"):
        return int(v[1:], 16)
    return int(v)


manifest = json.loads(open(os.path.join(ROOT, "tools", "tasks.json"),
                           encoding="utf-8").read())["tasks"]
by_name = {t["name"]: t for t in manifest}
consts = gf.numeric_consts_file(os.path.join(ROOT, "src/kernel/task-header.inc"))
jumps = gf.jumptable_addresses(root=ROOT)
tables = gf.lib_tables(root=ROOT)
lib_ids = gf.lib_ids(root=ROOT)
bindings = gf.libc_bindings(root=ROOT)

call_rows_by_lib = {}
for row in tables.call_rows:
    call_rows_by_lib.setdefault(row.library, []).append(row)

# --- every library: header, body entry table, fixups and no per-instance data ----
libs = [t for t in manifest if t.get("kind") == "lib"]
shipped = {n[4:] for n in tables.names if not n.startswith("LIB_RESERVED")}
check("manifest has all %d shipped kernel libraries" % len(shipped),
      {t["fsName"].split(".")[0].upper() for t in libs} == shipped,
      sorted(t["fsName"] for t in libs))

for t in libs:
    stem = t["fsName"].split(".")[0].upper()
    lib_name = "LIB_" + stem
    lib_id = lib_ids.get(lib_name)
    if lib_id is None:
        check("%s: kernel library table has %s" % (t["name"], lib_name), False)
        continue
    out = t.get("out") or (t["name"] + ".bin")
    blob = open(os.path.join(OUT, out), "rb").read()
    hdr = blob[:256]
    magic = struct.unpack_from("<H", hdr, 0)[0]
    origin = struct.unpack_from("<H", hdr, consts["HDR_ORIGIN"])[0]
    code = struct.unpack_from("<H", hdr, consts["HDR_CODE_SIZE"])[0]
    flags = hdr[consts["HDR_FLAGS"]]
    data_size = hdr[consts["HDR_DATA_SIZE"]]
    zpb, zpl = hdr[consts["HDR_ZP_BASE"]], hdr[consts["HDR_ZP_LEN"]]
    libmask = int.from_bytes(hdr[consts["HDR_LIBMASK"]:consts["HDR_LIBMASK"] + 3], "little")
    nlen = hdr[consts["HDR_NAME_LEN"]]
    trailer = consts["HDR_NAME_LEN"] + 1 + nlen
    nfix = struct.unpack_from("<H", hdr, trailer)[0]
    fixoff = struct.unpack_from("<H", hdr, trailer + 2)[0]
    fixups = [struct.unpack_from("<H", blob, 256 + code + 2 * i)[0]
              for i in range(nfix)]
    fixes = set(fixups)
    sentinel = struct.unpack_from("<H", blob, 256 + code + 2 * nfix)[0]
    name_ok = bytes(hdr[14:14 + nlen]) == to_screen(stem.lower())
    base_ok = (magic == consts["HDR_MAGIC"] and hdr[255] == consts["TASK_ABI"] and
               origin % 256 == 0 and code > 0 and len(blob) == 256 + code + 2 * nfix + 2 and
               fixoff == 256 + code and sentinel == 0xFFFF and
               all(fixups[i] < fixups[i + 1] for i in range(nfix - 1)) and
               all(f < code for f in fixups))
    check("%s: header valid, name %r, %d fixups" % (t["name"], stem.lower(), nfix),
          base_ok and name_ok, "magic=%06X abi=%d name=%r" % (magic, hdr[255],
                                                              hdr[14:14 + nlen]))
    check("%s: library has relocatable-only flag, no data/BSS, no ZP window, no libMask"
          % t["name"],
          flags == consts["KF_RELOCATABLE"] and data_size == 0 and
          zpb == 0 and zpl == 0 and libmask == 0,
          "flags=%02X data=%d zp=%02X/%d mask=%06X" % (flags, data_size, zpb, zpl, libmask))
    count = tables.entry_counts[lib_id]
    if "entries" in t:
        check("%s: manifest entries count matches kernel libEntryCount" % t["name"],
              len(t["entries"]) == count, "%d vs %d" % (len(t["entries"]), count))
    body_base = origin + 256
    ptrs = [struct.unpack_from("<H", blob, 256 + 2 * i)[0] for i in range(count)]
    table_ok = (len(blob) >= 256 + 2 * count and
                all(body_base <= p < body_base + code for p in ptrs) and
                all((2 * i + 1) in fixes for i in range(count)))
    check("%s: %d entry pointers are in the body and their high bytes are fixups"
          % (t["name"], count), table_ok,
          "ptrs=%s missing_fixups=%s"
          % ([hex(p) for p in ptrs],
             [2 * i + 1 for i in range(count) if (2 * i + 1) not in fixes]))

# --- kernel call rows match the jump table; stdio bindings match manifest order ---
rows_ok = True
for row in tables.call_rows:
    if row.entry not in jumps or row.library not in tables.names:
        rows_ok = False
        break
check("every libJump row names a real kernel entry and a known library", rows_ok)
stdio = by_name["stdio"]
stdio_rows = [r.entry for r in call_rows_by_lib["LIB_STDIO"]]
bound_entries = [e for e in stdio["entries"] if e in bindings]
expected_bound_rows = [bindings[e] for e in bound_entries]
check("bound stdio manifest entries follow the kernel row order",
      [r for r in stdio_rows if r in bindings.values()] == expected_bound_rows,
      "manifest=%r rows=%r" % (expected_bound_rows, stdio_rows))
check("stdio manifest keeps the two task-local malloc/free entries unbound",
      {e for e in stdio["entries"] if e not in bindings} == {"_malloc", "_free"},
      repr(sorted(set(stdio["entries"]) - set(bindings))))
check("every libc.spec binding targets a kernel entry in the stdio row set",
      all(target in jumps and target in stdio_rows
          for target in bindings.values()), repr(bindings))
check("every libc.spec binding is a stdio manifest entry", 
      len(bindings) == 6 and set(bindings) <= set(stdio["entries"]) and
      len(stdio["entries"]) == len(stdio_rows),
      "%d bindings, %d manifest entries, %d rows"
      % (len(bindings), len(stdio["entries"]), len(stdio_rows)))

# --- every C task: header/derived libMask; code references match the mask --------
addr_lib = {}
for row in tables.call_rows:
    if row.entry in jumps:
        addr_lib[jumps[row.entry]] = row.library
all_lib_bits = (1 << len(lib_ids)) - 1
c_tasks = [t for t in manifest if t.get("lang") == "c" and t.get("kind") != "lib"]
check("manifest has the expected C tasks", len(c_tasks) == 29, len(c_tasks))
for t in c_tasks:
    out = t.get("out") or (t["name"] + ".bin")
    blob = open(os.path.join(OUT, out), "rb").read()
    hdr = blob[:256]
    code = struct.unpack_from("<H", hdr, consts["HDR_CODE_SIZE"])[0]
    flags = hdr[consts["HDR_FLAGS"]]
    mask = int.from_bytes(hdr[consts["HDR_LIBMASK"]:consts["HDR_LIBMASK"] + 3], "little")
    data_size = hdr[consts["HDR_DATA_SIZE"]]
    zpb, zpl = hdr[consts["HDR_ZP_BASE"]], hdr[consts["HDR_ZP_LEN"]]
    body = blob[256:256 + code]
    found = set()
    for i in range(len(body) - 2):
        if body[i] in (0x20, 0x4C):          # JSR/JMP absolute to a library call row
            a = body[i + 1] | (body[i + 2] << 8)
            if a in addr_lib:
                found.add(addr_lib[a])
    want_mask = 0
    for lib in found:
        want_mask |= 1 << lib_ids[lib]
    ok = (struct.unpack_from("<H", hdr, 0)[0] == consts["HDR_MAGIC"] and
          hdr[255] == consts["TASK_ABI"] and bool(flags & consts["KF_RELOCATABLE"]) and
          data_size == t.get("dataSize", data_size) and
          zpb == parse_num(t.get("zpBase", zpb)) and
          zpl == parse_num(t.get("zpLen", zpl)) and
          mask == want_mask and (mask & ~all_lib_bits) == 0)
    check("%s: header fields and derived libMask %06X match code references"
          % (t["name"], mask), ok,
          "mask=%06X want=%06X libs=%r data=%d zp=%02X/%d"
          % (mask, want_mask, sorted(found), data_size, zpb, zpl))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
