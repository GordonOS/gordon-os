"""py65: C malloc/free reuse 256-byte page slabs before calling kMalloc again.

Compiles c_malloc_probe.c with cc-build.py and runs it under py65c, which
records every kMalloc page count and every kFree pointer:
* 10/20/50/150-byte mallocs all share one kMalloc page;
* freeing the 20-byte block and malloc(8) reuses that address without kMalloc;
* freeing slab blocks never reaches kFree;
* 250 and 253-byte requests still fit a 254-byte slab area (new page each
  only because prior allocations fragmented the free blocks);
* 254 and 600-byte requests fall back to page-granular kMalloc and kFree.

Usage: python tests/py65/c_malloc.py [root]
"""
import contextlib
import importlib.util
import io
import os
import re
import sys
import tempfile

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


probe_name = "c_malloc_probe"
probe_bin = os.path.join(ROOT, "tasks-out", probe_name + ".bin")
tmpdir = tempfile.TemporaryDirectory(prefix="c_malloc_")
try:
    spec = importlib.util.spec_from_file_location(
        "ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
    ccbuild = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ccbuild)
    task = {
        "name": probe_name,
        "source": os.path.join(ROOT, "tests", "py65", probe_name + ".c"),
        "origin": "$5000",
        "kind": "com",
        "dataSize": 192,
        "zpBase": "$02",
        "zpLen": "$50",
    }
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)

    t = CTask(ROOT, probe_name, page=0x60, is_com=True)
    out = t.run()
finally:
    tmpdir.cleanup()

print(out.strip())
lines = {}
for line in out.splitlines():
    if " " in line and "=" in line:
        key, rest = line.split(" ", 1)[0], line.split(" ", 1)[1]
        lines[key] = line

check("malloc(0) returns NULL", out.startswith("z=0000"), out[:40])
mt = re.search(r"tiny t1=([0-9A-F]{4}) t2=([0-9A-F]{4})", out)
if mt:
    t1, t2 = int(mt.group(1), 16), int(mt.group(2), 16)
    check("malloc(1) reserves a full free-list block and packs two in one page",
          t1 < t2 and (t1 & 0xFF00) == (t2 & 0xFF00) and t2 == t1 + 3, (t1, t2))
else:
    check("tiny allocations ran", False, out)
m = re.search(r"small a=([0-9A-F]{4}) b=([0-9A-F]{4}) c=([0-9A-F]{4}) e=([0-9A-F]{4}) same=(\d)", out)
check("10/20/50/150-byte allocations share one slab page", bool(m) and m.group(5) == "1", out)
if m:
    a, b, c, e = [int(x, 16) for x in m.groups()[:4]]
    check("slab allocations are distinct and ordered", len({a, b, c, e}) == 4 and a < b < c < e,
          (a, b, c, e))
    check("slab allocations have the expected packed offsets", b == a + 11 and c == b + 21 and e == c + 51,
          (a, b, c, e))
    check("slab allocations stay inside their 256-byte page", (a & 0xFF) >= 3 and (e & 0xFF) <= 0xFF, (a, e))
m = re.search(r"reuse b=([0-9A-F]{4}) d=([0-9A-F]{4}) r=(\d)", out)
check("freed slab block is reused for malloc(8) at the same address",
      bool(m) and m.group(3) == "1" and m.group(1) == m.group(2), out)
m = re.search(r"large f=([0-9A-F]{4}) g=([0-9A-F]{4}) h=([0-9A-F]{4}) big=([0-9A-F]{4})", out)
check("250/253/254/600-byte requests all succeed", bool(m), out)
check("data integrity across all allocations", "data=1" in out, out)

# kMalloc page counts: slab page 1 for small; slab pages 1,1,1 for 250,253,253? no:
# 250 (need 251) -> one new slab; 253 (need 254) -> another new slab (fragmented);
# 254 -> large page-kmalloc 1; 600 -> large page-kmalloc 3.
check("kMalloc call sequence matches slab reuse and page fallback",
      t.mallocs == [1, 1, 1, 1, 3], t.mallocs)
# Only the page-granular h (254) and big (600) pointers reach kFree.
check("kFree is called only for page-granular allocations",
      len(t.frees) == 2 and t.frees[0] == int(m.group(3), 16)
      and t.frees[1] == int(m.group(4), 16), t.frees)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
