"""py65: the overlay manager (src/tasks/overlay.inc) on the built ovltest.com.

The task's code is placed at a pool page and relocated with its own fixup table, as the
loader does; kReuFindFile and the syscall are served from Python, and the REU is modelled
(tools/py65overlay.py) so the manager's own transfers copy the task file's bytes, so it
runs exactly as built:

* init (overlay.lib's kOvInit, through the task's glue) finds every overlay file
  (ovltest.ovl with the directory, ovltest.ov1), checks the directory's head and each
  further file's stamp, and takes the page delta from taskHi; running it again leaves the
  window alone.
* ensure puts each overlay in the window relocated by that delta: at page $53 (delta 2)
  the window equals the check assembly byte for byte; at page $70 every fixup byte is
  the base byte plus the delta and every other byte the base byte.
* the overlay already resident costs no transfer; a nested change (depth set) is refused
  with OV_ERR_BUSY and leaves the window alone; reset clears the depth; an overlay
  number out of range is OV_ERR_RANGE; kPtr and srcPtr survive a change.
* a wrong stamp in either overlay file, a missing second file and no overlay files at
  all leave ok = 0 and every entry refuses with OV_ERR_NOFILE; a file cut short inside
  an overlay gives OV_ERR_READ, leaves res = $FF, and the next entry loads cleanly.

Usage: python tests/py65/overlay_load.py [root]
"""
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65overlay import (KPTR, SRCPTR, OV_ERR_BUSY, OV_ERR_NOFILE,  # noqa: E402
                         OV_ERR_RANGE, OV_ERR_READ, Task, TaskFile)

OUT = os.path.join(ROOT, "tasks-out")
TF = TaskFile(ROOT, "ovltest", "ovltest")
FILE, COUNT, OVL = TF.data, TF.count, TF.files
WIN_OFF, STAMP_OFF, WIN_SIZE = TF.win_off, TF.stamp_off, TF.win_size
INIT, ENSURE, RESET, RES, DEPTH, OK, DELTA = TF.init, TF.ensure, TF.reset, TF.res, TF.depth, TF.ok, TF.delta
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def task(page, **kw):
    return Task(TF, page, **kw)


expected = TF.expected
overlay = TF.overlay


# --- the file -----------------------------------------------------------------
check("ovltest.ovl starts with the directory ('O','V')", OVL[0][0:2] == b"OV", repr(OVL[0][0:2]))
check("the directory's stamp is the code's stamp word",
      OVL[0][2:4] == FILE[256 + STAMP_OFF:256 + STAMP_OFF + 2])
check("three overlays, a %d-byte window, two files" % WIN_SIZE,
      COUNT == 3 and struct.unpack_from("<H", OVL[0], 5)[0] == WIN_SIZE and TF.nfiles == 2)
check("ovltest.ov1 starts 'O','V' + the same stamp", OVL[1][0:4] == OVL[0][0:4])
check("overlays 0 and 1 are in the first file, 2 in the second",
      [overlay(k)[0] for k in range(COUNT)] == [0, 0, 1])

# --- init and every overlay at page $53 (delta 2: the check assembly) -------------
t = task(0x53)
c, _ = t.call(INIT)
check("init: C=0, ok = 1, delta 2", c == 0 and t.mem[t.a(OK)] == 1 and t.mem[t.a(DELTA)] == 2,
      "C=%d ok=%d delta=%d" % (c, t.mem[t.a(OK)], t.mem[t.a(DELTA)]))
check("init: the window is empty (res = $FF)", t.mem[t.a(RES)] == 0xFF, "$%02X" % t.mem[t.a(RES)])
for k in range(COUNT):
    chk = open(os.path.join(OUT, "temp", "ovltest.ov%d.check.bin" % k), "rb").read()
    c, a = t.call(ENSURE, a=k)
    check("ensure(%d) at page $53: the window equals the check assembly" % k,
          c == 0 and t.window(len(chk)) == chk and t.mem[t.a(RES)] == k, "C=%d A=%d" % (c, a))

win = t.window(WIN_SIZE)
c, _ = t.call(INIT)
check("init again: C=0, the resident overlay untouched",
      c == 0 and t.mem[t.a(RES)] == 2 and t.window(WIN_SIZE) == win, "C=%d res=%d" % (c, t.mem[t.a(RES)]))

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
c, _ = t.call(ENSURE, a=0)
check("a change gives kPtr and srcPtr back as they were",
      c == 0 and peek(KPTR, 2) == [0x12, 0x34] and peek(SRCPTR, 2) == [0x56, 0x78])

# --- overlay files that are not this build's, or are missing -----------------------------
bad0 = bytearray(OVL[0]); bad0[2] ^= 0xFF
bad1 = bytearray(OVL[1]); bad1[2] ^= 0xFF
for label, kw in (("a wrong stamp in ovltest.ovl", dict(files=[bad0, OVL[1]])),
                  ("a wrong stamp in ovltest.ov1", dict(files=[OVL[0], bad1])),
                  ("ovltest.ov1 missing", dict(files=[OVL[0]])),
                  ("no overlay files", dict(names=["other.ovl", "other.ov1"]))):
    t = task(0x60, **kw)
    c, _ = t.call(INIT)
    c2, a = t.call(ENSURE, a=0)
    check("%s: init C=1, ok = 0, an entry is OV_ERR_NOFILE" % label,
          c == 1 and t.mem[t.a(OK)] == 0 and c2 == 1 and a == OV_ERR_NOFILE, "C=%d ok=%d A=%d" % (c, t.mem[t.a(OK)], a))

# --- a file cut short inside overlay 2 -----------------------------------------------
_, body2, len2, _ = overlay(2)
t = task(0x60, files=[OVL[0], OVL[1][:body2 + len2 // 2]])
t.call(INIT)
c, a = t.call(ENSURE, a=2)
check("a file cut inside overlay 2: OV_ERR_READ and res = $FF",
      c == 1 and a == OV_ERR_READ and t.mem[t.a(RES)] == 0xFF, "C=%d A=%d res=$%02X" % (c, a, t.mem[t.a(RES)]))
c, a = t.call(ENSURE, a=1)
check("... and the next entry loads overlay 1 cleanly",
      c == 0 and t.window(len(expected(1, 0x0F))) == expected(1, 0x0F), "C=%d A=%d" % (c, a))

# --- bank ends: a 512 KB step and a plain bank boundary inside overlay 2's body ----------
from py65overlay import FS_DATA_BASE  # noqa: E402
_, body2, len2, _ = overlay(2)
for label, step in (("a 512 KB step ($080000)", 0x080000), ("a bank boundary ($070000)", 0x070000)):
    off = step - FS_DATA_BASE - (body2 + 100)       # the step falls 100 bytes into overlay 2
    t = task(0x60, offsets=[0x012345, off])         #   in ovltest.ov1
    c0, _ = t.call(INIT)
    c, a = t.call(ENSURE, a=2)
    check("overlay 2 across %s: the window is right (two transfers)" % label,
          c0 == 0 and c == 0 and t.window(len2) == expected(2, 0x0F) and t.reads >= 2,
          "C=%d A=%d transfers=%d" % (c, a, t.reads))

# --- files up to 64 KB: an overlay 40 KB into its file, and a read that would pass 64 KB ---
def moved(pos, size):
    """ovltest's files with overlay 2 moved to `pos` in a second file of `size` bytes."""
    f2, b2, l2, _ = overlay(2)
    e = 8 + 9 * 2
    n2 = struct.unpack_from("<H", OVL[0], e + 7)[0]
    first = bytearray(OVL[0])
    struct.pack_into("<HHH", first, e + 1, pos, l2, (pos + l2) & 0xFFFF)
    second = bytearray(size)
    second[0:4] = OVL[1][0:4]
    part = OVL[1][b2:b2 + l2 + 2 * n2 + 2][:max(0, size - pos)]   # what fits in the file
    second[pos:pos + len(part)] = part
    return [bytes(first), bytes(second)]


t = task(0x60, files=moved(40000, 41000), offsets=[0x012345, 0x100000])
t.call(INIT)
c, a = t.call(ENSURE, a=2)
check("overlay 2 at 40 KB into a 41 KB file: the window is right",
      c == 0 and t.window(len(expected(2, 0x0F))) == expected(2, 0x0F), "C=%d A=%d" % (c, a))
t = task(0x60, files=moved(0xFF80, 0xFFFF), offsets=[0x012345, 0x100000])
t.call(INIT)
c, a = t.call(ENSURE, a=2)
check("a body that would run past 64 KB: refused (OV_ERR_READ), nothing read past the end",
      c == 1 and a == OV_ERR_READ, "C=%d A=%d" % (c, a))

# --- reentrancy: task A is preempted in the middle of a change and task B makes its own ---
from py65overlay import KARG  # noqa: E402
t = task(0x60)
b_base = t.place(0x70, slot=4)                      # task B: another copy, slot 4
lib_lo, lib_hi = 0x9000, 0x9000 + 0x400
t.call(INIT)                                        # A: slot 3, page $60
t.start(t.a(ENSURE), a=2)                           # A starts loading overlay 2 (48 fixups)
paused = False
for _ in range(200000):
    t.step()
    mpu = t.mpu
    if lib_lo <= mpu.pc < lib_hi and not mpu.p & 4 and t.reads >= 3 and t.mem[KARG + 6] < 48:
        paused = True                               # interrupts on, a buffer of fixups done
        break
check("reentrancy: task A paused in the middle of its change, interrupts on", paused)
saved = (mpu.a, mpu.x, mpu.y, mpu.p, mpu.pc, mpu.sp, [t.mem[0x100 + i] for i in range(256)],
         [t.mem[KARG + i] for i in range(8)], [t.mem[a] for a in (KPTR, KPTR + 1, SRCPTR, SRCPTR + 1)])
for i in range(8):                                  # what B's own context brings in
    t.mem[KARG + i] = 0xA5
t.slot = 4
b_off = b_base - t.base
cb, _ = t.call(b_off + INIT)
cb2, _ = t.call(b_off + ENSURE, a=1)                # B loads overlay 1 through the same library
b_ok = cb == 0 and cb2 == 0 and bytes(t.mem[b_base + WIN_OFF + i] for i in range(len(expected(1, 0x1F)))) == expected(1, 0x1F)
t.slot = 3                                          # A's context comes back, as the scheduler restores it
mpu.a, mpu.x, mpu.y, mpu.p, mpu.pc, mpu.sp = saved[:6]
for i in range(256):
    t.mem[0x100 + i] = saved[6][i]
for i in range(8):
    t.mem[KARG + i] = saved[7][i]
for a_, v in zip((KPTR, KPTR + 1, SRCPTR, SRCPTR + 1), saved[8]):
    t.mem[a_] = v
for _ in range(500000):
    if t.step():
        break
check("reentrancy: B's change in the middle of A's loads B's overlay 1 correctly", b_ok)
check("reentrancy: A then finishes with overlay 2 correct in its own window",
      not mpu.p & 1 and t.mem[t.a(RES)] == 2 and t.window(len(expected(2, 0x0F))) == expected(2, 0x0F),
      "C=%d res=%d" % (mpu.p & 1, t.mem[t.a(RES)]))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
