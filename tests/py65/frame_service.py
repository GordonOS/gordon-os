"""py65: the frame-start work in irqHandler -- the raster test and the colour apply.

* The raster test reads $D019 bit 0 only. Bits 4-6 of $D019 always read 1, so with
  no raster flag the register reads $70: the raster branch must NOT run (no sprite
  commit, no frame count) on a CIA tick. With the flag up ($F1) it runs, and the
  acknowledgement writes $01.
* gfxColorApply writes the display owner's four colours (taskGfxBorder/Bg0/Bg1/Bg2)
  to $D020-$D023 and clears gfxColorPending -- only early in the frame (before
  COLOR_DEADLINE, and not on lines 256-311, where $D012 wraps); too late, it writes
  nothing and leaves the flag for the next frame. With no display owner it clears the
  flag and writes nothing.
* In the raster branch a pending colour is applied before the sprite commit.

Usage: python tests/py65/frame_service.py [root]
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
sys.argv = [sys.argv[0]]
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = bytearray(16 * 1024 * 1024)
fails = 0
OWNER = 3
COLOURS = (0x05, 0x06, 0x07, 0x08)          # border, bg0, bg1, bg2


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def machine(line, focus=OWNER, pending=1):
    m = mc.Machine(prg, reu, sym)
    S = m.S
    m.poke(S("kbFocus"), focus)
    for i, name in enumerate(("taskGfxBorder", "taskGfxBg0", "taskGfxBg1", "taskGfxBg2")):
        m.poke(S(name) + OWNER, COLOURS[i])
    m.poke(S("gfxColorPending"), pending)
    m.mem[0xD011] = 0x3B | (0x80 if line >= 256 else 0)
    m.mem[0xD012] = line & 0xFF
    for a in range(0xD020, 0xD024):
        m.mem[a] = 0xEE
    return m


def colours(m):
    return tuple(m.mem[a] for a in range(0xD020, 0xD024))


# --- gfxColorApply ----------------------------------------------------------------
m = machine(0)
m.run(m.S("gfxColorApply"))
check("line 0: the owner's four colours are written", colours(m) == COLOURS, str(colours(m)))
check("line 0: the pending flag is cleared", m.mem[m.S("gfxColorPending")] == 0)

for line, why in ((20, "past COLOR_DEADLINE"), (260, "line 260 ($D012 wraps to 4)")):
    m = machine(line)
    m.run(m.S("gfxColorApply"))
    check("%s: nothing is written" % why, colours(m) == (0xEE,) * 4, str(colours(m)))
    check("%s: the flag waits for the next frame" % why, m.mem[m.S("gfxColorPending")] == 1)

m = machine(0, focus=0xFF)
m.run(m.S("gfxColorApply"))
check("no display owner: nothing is written", colours(m) == (0xEE,) * 4, str(colours(m)))
check("no display owner: the flag is cleared", m.mem[m.S("gfxColorPending")] == 0)


# --- the raster test in irqHandler --------------------------------------------------
def dispatch(d019, pending):
    """Run irqHandler until it reaches the raster commit or leaves the raster branch.
    Returns (which, writes to $D019, colours)."""
    m = machine(0, pending=pending)
    m.mem.subscribe_to_read([0xD019], lambda a: d019)
    writes = []
    m.mem.subscribe_to_write([0xD019], lambda a, v: writes.append(v))
    mpu = m.mpu
    mpu.sp = 0xFF
    for b in (0x12, 0x34, 0x20):              # PC hi, PC lo, status with B clear
        m.push(b)
    mpu.pc = m.S("irqHandler")
    stops = {m.S("rasterCommit"): "commit", m.S("irqNotVic"): "not raster"}
    for _ in range(5000):
        if mpu.pc in stops:
            return stops[mpu.pc], writes, colours(m)
        mpu.step()
    return "lost", writes, colours(m)


which, writes, cols = dispatch(0x70, pending=1)
check("$D019 = $70 (no raster flag): the raster branch is skipped", which == "not raster", which)
check("... and $D019 is not written", writes == [], str(writes))
check("... and no colour is applied on a CIA tick", cols == (0xEE,) * 4, str(cols))
which, writes, cols = dispatch(0xF1, pending=1)
check("$D019 = $F1 (raster flag up): the sprite commit runs", which == "commit", which)
check("... the acknowledgement writes $01", writes == [0x01], str(writes))
check("... and the pending colour is applied before the commit", cols == COLOURS, str(cols))
which, writes, cols = dispatch(0xF1, pending=0)
check("nothing pending: the commit runs and no colour is written",
      which == "commit" and cols == (0xEE,) * 4, "%s %s" % (which, cols))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
