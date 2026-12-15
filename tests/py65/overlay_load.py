"""py65: the overlay manager (src/tasks/overlay.inc) on the built ovltest.com.

The task's code is placed at a pool page and relocated with its own fixup table, as the
loader does; kReuFindFile and the syscall are served from Python, and the REU is modelled
(tools/py65overlay.py) so the manager's own transfers copy the task file's bytes, so it
runs exactly as built:

* init (assembled into the window) opens the file, finds the directory after the fixup
  table, checks the magic, the stamp, the count and the window size, and takes the page
  delta from taskHi; once an overlay has replaced it, a second init is refused.
* ensure puts each overlay in the window relocated by that delta: at page $53 (delta 2)
  the window equals the check assembly byte for byte; at page $70 every fixup byte is
  the base byte plus the delta and every other byte the base byte.
* the overlay already resident costs no transfer; a nested change (depth set) is refused
  with OV_ERR_BUSY and leaves the window alone; reset clears the depth; an overlay
  number out of range is OV_ERR_RANGE; kPtr, srcPtr and kArg..kArg+7 survive a change.
* a wrong stamp, a file without overlays and a missing file leave ok = 0 and every
  entry refuses with OV_ERR_NOFILE; a file cut short inside an overlay gives
  OV_ERR_READ, leaves res = $FF, and the next entry loads cleanly.

Usage: python tests/py65/overlay_load.py [root]
"""
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65overlay import (KARG, KPTR, SRCPTR, OV_ERR_BUSY, OV_ERR_NOFILE,  # noqa: E402
                         OV_ERR_RANGE, OV_ERR_READ, Task, TaskFile)

OUT = os.path.join(ROOT, "tasks-out")
TF = TaskFile(ROOT, "ovltest")
FILE, DIR, COUNT = TF.data, TF.dir, TF.count
WIN_OFF, STAMP_OFF, WIN_SIZE = TF.win_off, TF.stamp_off, TF.win_size
INIT, ENSURE, RESET, RES, DEPTH, OK, DELTA = TF.init, TF.ensure, TF.reset, TF.res, TF.depth, TF.ok, TF.delta
FS_NAME = "ovltest.com"
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def task(page, **kw):
    return Task(TF, page, kw.pop("name", FS_NAME), **kw)


expected = TF.expected
overlay = TF.overlay


# --- the file -----------------------------------------------------------------
check("the directory follows the fixup table ('O','V')", FILE[DIR:DIR + 2] == b"OV", repr(FILE[DIR:DIR + 2]))
check("the directory's stamp is the code's stamp word",
      FILE[DIR + 2:DIR + 4] == FILE[256 + STAMP_OFF:256 + STAMP_OFF + 2])
check("three overlays, a %d-byte window" % WIN_SIZE, COUNT == 3 and struct.unpack_from("<H", FILE, DIR + 5)[0] == WIN_SIZE)

# --- init and every overlay at page $53 (delta 2: the check assembly) -------------
t = task(0x53)
c, _ = t.call(INIT)
check("init: C=0, ok = 1, delta 2", c == 0 and t.mem[t.a(OK)] == 1 and t.mem[t.a(DELTA)] == 2,
      "C=%d ok=%d delta=%d" % (c, t.mem[t.a(OK)], t.mem[t.a(DELTA)]))
check("init: the window still holds init (res = $FE)", t.mem[t.a(RES)] == 0xFE, "$%02X" % t.mem[t.a(RES)])
for k in range(COUNT):
    chk = open(os.path.join(OUT, "temp", "ovltest.ov%d.check.bin" % k), "rb").read()
    c, a = t.call(ENSURE, a=k)
    check("ensure(%d) at page $53: the window equals the check assembly" % k,
          c == 0 and t.window(len(chk)) == chk and t.mem[t.a(RES)] == k, "C=%d A=%d" % (c, a))

c, _ = t.call(INIT)
check("init again once an overlay has replaced it: refused (C=1)", c == 1)

# --- the same at page $70 (delta $1F), against the base bytes and the fixups -------
t = task(0x70)
t.call(INIT)
for k in (2, 0, 1, 2):
    c, a = t.call(ENSURE, a=k)
    check("ensure(%d) at page $70: base bytes, every fixup moved by $1F" % k,
          c == 0 and t.window(len(expected(k, 0x1F))) == expected(k, 0x1F), "C=%d A=%d" % (c, a))

# --- resident, refused, reset, range, preserved -------------------------------------
c, _ = t.call(ENSURE, a=2)
check("the resident overlay again: C=0 and no transfer", c == 0 and t.reads == 0, "%d transfers" % t.reads)
t.mem[t.a(DEPTH)] = 1
win = t.window(WIN_SIZE)
c, a = t.call(ENSURE, a=0)
check("a change with the depth set: OV_ERR_BUSY, the window untouched",
      c == 1 and a == OV_ERR_BUSY and t.window(WIN_SIZE) == win and t.mem[t.a(RES)] == 2, "C=%d A=%d" % (c, a))
t.call(RESET)
check("reset clears the depth", t.mem[t.a(DEPTH)] == 0)
c, a = t.call(ENSURE, a=COUNT)
check("an overlay number out of range: OV_ERR_RANGE", c == 1 and a == OV_ERR_RANGE, "C=%d A=%d" % (c, a))
def peek(a, n):
    return [t.mem[a + i] for i in range(n)]


for i, v in enumerate([0x12, 0x34, 0x56, 0x78]):
    t.mem[(KPTR, KPTR + 1, SRCPTR, SRCPTR + 1)[i]] = v
for i in range(8):
    t.mem[KARG + i] = 0x80 + i
c, _ = t.call(ENSURE, a=0)
check("a change keeps kPtr, srcPtr and kArg..kArg+7",
      c == 0 and peek(KPTR, 2) == [0x12, 0x34] and peek(SRCPTR, 2) == [0x56, 0x78]
      and peek(KARG, 8) == list(range(0x80, 0x88)))

# --- a file that is not this build, has no overlays, or is not there ------------------
bad_stamp = bytearray(FILE)
bad_stamp[DIR + 2] ^= 0xFF
for label, kw in (("a wrong stamp", dict(image=bytes(bad_stamp))),
                  ("a file without overlays", dict(image=FILE[:DIR])),
                  ("no file under the name", dict(name="other.com"))):
    t = task(0x60, **kw)
    c, _ = t.call(INIT)
    c2, a = t.call(ENSURE, a=0)
    check("%s: init C=1, ok = 0, an entry is OV_ERR_NOFILE" % label,
          c == 1 and t.mem[t.a(OK)] == 0 and c2 == 1 and a == OV_ERR_NOFILE, "C=%d ok=%d A=%d" % (c, t.mem[t.a(OK)], a))

# --- a file cut short inside overlay 2 -----------------------------------------------
body2, len2, _ = overlay(2)
t = task(0x60, image=FILE[:body2 + len2 // 2])
t.call(INIT)
c, a = t.call(ENSURE, a=2)
check("a file cut inside overlay 2: OV_ERR_READ and res = $FF",
      c == 1 and a == OV_ERR_READ and t.mem[t.a(RES)] == 0xFF, "C=%d A=%d res=$%02X" % (c, a, t.mem[t.a(RES)]))
c, a = t.call(ENSURE, a=1)
check("... and the next entry loads overlay 1 cleanly",
      c == 0 and t.window(len(expected(1, 0x0F))) == expected(1, 0x0F), "C=%d A=%d" % (c, a))

# --- bank ends: a 512 KB step and a plain bank boundary inside overlay 2's body ----------
from py65overlay import FS_DATA_BASE  # noqa: E402
body2, len2, _ = overlay(2)
for label, step in (("a 512 KB step ($080000)", 0x080000), ("a bank boundary ($070000)", 0x070000)):
    off = step - FS_DATA_BASE - (body2 + 100)       # the step falls 100 bytes into overlay 2
    t = task(0x60, file_offset=off)
    c0, _ = t.call(INIT)
    c, a = t.call(ENSURE, a=2)
    check("overlay 2 across %s: the window is right (two transfers)" % label,
          c0 == 0 and c == 0 and t.window(len2) == expected(2, 0x0F) and t.reads >= 2,
          "C=%d A=%d transfers=%d" % (c, a, t.reads))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
