"""py65: the C overlay path on the built covl.com.

tools/cc-build.py links the two C overlay sources at the task's window with
cfg/gos-ovl.cfg, takes their bodies and fixups from the ld65 GOS output writer,
writes covl.ovl and covl.ov1 and patches the task's build stamp. The probe runs the built demo at
two pool pages (delta 0 and delta $10) and checks:

* the overlay files and the task's stamp word agree;
* both C overlays fit the window, carry real fixups, and their entry function
  starts at the window;
* gos_ov_init, gos_ov_enter/gos_ov_leave, the depth guard, the range refusal and
  the resident-function/global references work after relocation;
* a wrong stamp makes init fail.

Usage: python tests/py65/c_overlay.py [root]
"""
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402

OUT = os.path.join(ROOT, "tasks-out")
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def label_addr(name):
    for line in open(os.path.join(OUT, "covl.lbl"), encoding="utf-8"):
        if line.startswith("al ") and line.rstrip().endswith("." + name):
            return int(line.split()[1], 16)
    raise RuntimeError("covl.lbl has no " + name)


first = open(os.path.join(OUT, "covl.ovl"), "rb").read()
second = open(os.path.join(OUT, "covl.ov1"), "rb").read()
task = open(os.path.join(OUT, "covl.bin"), "rb").read()
check("covl.ovl: 'O','V', two overlays, 128-byte window, two files",
      first[0:2] == b"OV" and first[4] == 2 and
      struct.unpack_from("<H", first, 5)[0] == 128 and first[7] == 2,
      repr(first[:8]))
check("covl.ov1: 'O','V' and the same stamp", second[0:4] == first[0:4], repr(second[:4]))
head = label_addr("_gos_ov_head") - 0x5100
check("the task's stamp word equals the overlay files' stamp",
      task[256 + head + 2:256 + head + 4] == first[2:4],
      "%s vs %s" % (task[256 + head + 2:256 + head + 4].hex(), first[2:4].hex()))
entries = [struct.unpack_from("<BHHHH", first, 8 + 9 * k) for k in range(2)]
check("overlays are in files 0 and 1 and both are in the window with fixups",
      [e[0] for e in entries] == [0, 1] and
      all(e[2] <= 128 and e[4] > 0 for e in entries),
      repr(entries))

want = [
    "covl: C overlays from overlay.lib",
    "covl: init ok",
    "covl: busy returns 2 (want 2)",
    "covl: overlay 0 = 42 (want 42)",
    "covl: overlay 1 = 77 (want 77)",
    "covl: overlay 0 again = 42 (want 42)",
    "covl: enter(2) refused err=3 (want 3)",
    "covl: done",
]
for page in (0x60, 0x70):
    t = CTask(ROOT, "covl", page=page, is_com=True)
    t.enable_overlays("covl")
    out = t.run()
    lines = [l.strip() for l in out.splitlines() if l.strip()]
    check("covl at page $%02X runs the C overlays and relocates them correctly" % page,
          lines == want, repr(lines))
    check("covl at page $%02X reads its overlay files through overlay.lib" % page,
          t.ov_reads > 0, t.ov_reads)

bad = CTask(ROOT, "covl", page=0x60, is_com=True)
bad.enable_overlays("covl")
bad.ov_files[0] = bytearray(bad.ov_files[0])
bad.ov_files[0][2] ^= 0xFF
out = bad.run()
check("a wrong overlay stamp makes gos_ov_init fail",
      "covl: init failed" in out, repr(out))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
