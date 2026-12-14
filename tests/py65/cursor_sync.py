"""py65 test of the cursor-record sync (main.asm: curSyncTail, curSyncSet, csSync).

A surface's cursor position lives in its video-matrix tail ($07E8 column, $07E9 row), and a
display hand-over restores it from there, so every path that moves the cursor writes the
record while its task owns the display. Checked against the built kernel:

* setCursor, printChar, newline and printGlyph leave the record equal to the live cursor when
  curTask == kbFocus, and leave it alone when another task owns the display.
* Every write to the record is made with I set: an F-key display switch runs in the IRQ tick,
  and one landing between the focus test and the writes would put this task's cursor into
  the record of the surface just switched in.
* setCursor keeps A, X, Y, the flags and the caller's interrupt state (tasks do
  `lda #ch / jsr kSetCursor / jsr kPrintChar`).
* printChar, newline and printGlyph return with I clear and A = the restored cursorOn, the
  flags they returned before the sync.

Usage: python tests/py65/cursor_sync.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = bytearray(16 * 1024 * 1024)

TAIL_COL, TAIL_ROW = 0x07E8, 0x07E9            # GFX_MATRIX_BASE + GFX_CURSOR_COL / ROW
ME = pk.MEASURED_TASK
OTHER = ME + 1
I_FLAG, C_FLAG = 0x04, 0x01
GLYPH = 0x6000                                  # printGlyph's 8 source bytes
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def machine(focus=ME):
    m = pk.Machine(prg, reu, sym)
    pk.font_state(m, 0)                         # slot ME alive, displayed; cursor (5, 5)
    m.poke(m.S("kbFocus"), focus)
    m.poke(m.S("cursorOn"), 0x01)               # restored by the print paths: A on return
    m.poke(TAIL_COL, 0xEE, 0xEE)
    m.poke(GLYPH, *([0x3C] * 8))
    m.writes = []
    m.mem.subscribe_to_write([TAIL_COL, TAIL_ROW],
                             lambda a, v: m.writes.append((a, v, m.mpu.p & I_FLAG)))
    return m


def call(m, name, a=0, x=0, y=0, p=0x24):
    """Run `name` from a jsr with status p. Returns the CPU after its rts."""
    S = m.S
    m.mpu.sp = 0xFF
    m.push((pk.SENTINEL - 1) >> 8)
    m.push((pk.SENTINEL - 1) & 0xFF)
    mpu = m.mpu
    mpu.a, mpu.x, mpu.y, mpu.pc, mpu.p = a, x, y, S(name), p
    for _ in range(2000000):
        if mpu.pc == pk.SENTINEL:
            return mpu
        mpu.step()
    sys.exit("cursor_sync: %s did not return (pc=$%04X)" % (name, mpu.pc))


def record(m):
    return m.mem[TAIL_COL], m.mem[TAIL_ROW]


def live(m):
    return m.mem[m.S("cursorCol")], m.mem[m.S("cursorRow")]


def under_sei(m):
    return bool(m.writes) and all(i for _, _, i in m.writes)


# --- setCursor -------------------------------------------------------------------------
for p, label in ((0x24, "I set, C clear"), (0x21, "I clear, C set"), (0xE7, "I set, C set, N V set")):
    m = machine()
    mpu = call(m, "setCursor", a=0x5A, x=12, y=7, p=p)
    check("setCursor (%s): the record follows the cursor to (12, 7)" % label,
          record(m) == (12, 7) and live(m) == (12, 7), "record %s live %s" % (record(m), live(m)))
    check("setCursor (%s): A, X, Y and the flags come back as they went in" % label,
          (mpu.a, mpu.x, mpu.y, mpu.p | 0x30) == (0x5A, 12, 7, p | 0x30),
          "A=$%02X X=%d Y=%d P=$%02X" % (mpu.a, mpu.x, mpu.y, mpu.p))
    check("setCursor (%s): the record is written with I set" % label, under_sei(m), str(m.writes))

m = machine(focus=OTHER)
call(m, "setCursor", x=12, y=7)
check("setCursor, another task displayed: the displayed record is left alone",
      record(m) == (0xEE, 0xEE) and live(m) == (12, 7), "record %s live %s" % (record(m), live(m)))

# --- printChar, newline, printGlyph ----------------------------------------------------
for name, args, want in (("printChar", {"a": 0x01}, (6, 5)),
                         ("newline", {}, (0, 6)),
                         ("printGlyph", {}, (6, 5))):
    m = machine()
    m.poke(m.S("kPtr"), GLYPH & 0xFF, GLYPH >> 8)   # printGlyph's source (ignored by the others)
    mpu = call(m, name, **args)
    check("%s: the record follows the cursor to %s" % (name, want),
          record(m) == want and live(m) == want, "record %s live %s" % (record(m), live(m)))
    check("%s: the record is written with I set" % name, under_sei(m), str(m.writes))
    check("%s: returns with I clear and A = cursorOn ($01)" % name,
          not mpu.p & I_FLAG and mpu.a == 0x01, "A=$%02X P=$%02X" % (mpu.a, mpu.p))
    m = machine(focus=OTHER)
    m.poke(m.S("kPtr"), GLYPH & 0xFF, GLYPH >> 8)
    call(m, name, **args)
    check("%s, another task displayed: the displayed record is left alone" % name,
          record(m) == (0xEE, 0xEE), "record %s" % (record(m),))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
