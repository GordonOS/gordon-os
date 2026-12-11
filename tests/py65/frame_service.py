"""py65: the frame service -- CIA #2's NMI frame timer, the NMI handler, and the raster test.

* frmTimerInit (boot) measures the last raster line on a simulated PAL, NTSC and first-
  NTSC VIC, loads the matching period (latch = frame cycles - 1), sets the on-time limit,
  and starts the timer (CRA = $11) on the fire line (PAL 300, NTSC 13) with the NMI
  enabled ($DD0D = $81).
* frameService writes the display owner's four colours (taskGfxBorder/Bg0/Bg1/Bg2) to
  $D020-$D023 and clears gfxColorPending -- only while the timer says the NMI is on
  time ($DD05 >= frmOnTimeHi); late, it writes nothing and leaves the flag. With no
  display owner it clears the flag and writes nothing.
* nmiHandler: the timer flag runs frameService and returns with A, X, Y as they were;
  RESTORE with RUN/STOP held marks the display owner in breakReq and clears I in the
  saved status of a task interrupted in the pool; a pushed status with B set (an NMI
  that took a BRK's vector) goes to irqBrk.
* irqHandler reads $D019 bit 0 only (bits 4-6 always read 1): $70 skips the sprite
  commit, $F1 runs it and acknowledges with $01, and the raster branch applies no
  colour (that is the NMI's job now).
* stackDma parks SP at SD_PARK_SP before the switch-in transfer, so an NMI between the
  transfer and the `txs` pushes below every task's stack.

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
RET = 0x6000                                  # an interrupted PC inside the task pool


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def machine(timer_hi=0x4C, focus=OWNER, pending=1, on_time=0x47):
    m = mc.Machine(prg, reu, sym)
    S = m.S
    m.poke(S("kbFocus"), focus)
    for i, name in enumerate(("taskGfxBorder", "taskGfxBg0", "taskGfxBg1", "taskGfxBg2")):
        m.poke(S(name) + OWNER, COLOURS[i])
    m.poke(S("gfxColorPending"), pending)
    m.poke(S("frmOnTimeHi"), on_time)
    m.mem[0xDD05] = timer_hi
    for a in range(0xD020, 0xD024):
        m.mem[a] = 0xEE
    return m


def colours(m):
    return tuple(m.mem[a] for a in range(0xD020, 0xD024))


# --- frmTimerInit on three simulated VICs -------------------------------------------
for name, cyc, lines, latch, fire, on_time, std in (
        ("PAL", 63, 312, 19655, 300, 0x47, 0),
        ("NTSC", 65, 263, 17094, 13, 0x3D, 1),
        ("first NTSC", 64, 262, 16767, 13, 0x3C, 2)):
    m = mc.Machine(prg, reu, sym)
    mpu = m.mpu
    line = lambda a, c=cyc, n=lines: (mpu.processorCycles // c) % n
    m.mem.subscribe_to_read([0xD012], lambda a: line(a) & 0xFF)
    m.mem.subscribe_to_read([0xD011], lambda a: 0x3B | (0x80 if line(a) >= 256 else 0))
    started = []
    m.mem.subscribe_to_write([0xDD0E], lambda a, v: started.append((v, line(a))) if v else None)
    m.run(m.S("frmTimerInit"), cap=3000000)
    lat = m.mem[0xDD04] | m.mem[0xDD05] << 8
    check("%s: the latch is the frame less one (%d)" % (name, latch), lat == latch, str(lat))
    check("%s: standard %d, on-time limit $%02X" % (name, std, on_time),
          m.mem[m.S("frmStandard")] == std and m.mem[m.S("frmOnTimeHi")] == on_time,
          "%d $%02X" % (m.mem[m.S("frmStandard")], m.mem[m.S("frmOnTimeHi")]))
    check("%s: the timer starts continuous on line %d" % (name, fire),
          started and started[-1][0] == 0x11 and started[-1][1] == fire, str(started))
    check("%s: the NMI is enabled on underflow" % name, m.mem[0xDD0D] == 0x81, "$%02X" % m.mem[0xDD0D])

# --- frameService --------------------------------------------------------------------
m = machine(timer_hi=0x4C)
m.run(m.S("frameService"))
check("on time: the owner's four colours are written", colours(m) == COLOURS, str(colours(m)))
check("on time: the pending flag is cleared", m.mem[m.S("gfxColorPending")] == 0)
m = machine(timer_hi=0x40)
m.run(m.S("frameService"))
check("late (an REU transfer held the NMI): nothing is written", colours(m) == (0xEE,) * 4, str(colours(m)))
check("late: the flag waits for the next frame", m.mem[m.S("gfxColorPending")] == 1)
m = machine(focus=0xFF)
m.run(m.S("frameService"))
check("no display owner: nothing is written, the flag is cleared",
      colours(m) == (0xEE,) * 4 and m.mem[m.S("gfxColorPending")] == 0, str(colours(m)))


# --- nmiHandler ----------------------------------------------------------------------
def nmi(dd0d, status, dc01=0xFF, parent=1):
    m = machine()
    S = m.S
    m.mem.subscribe_to_read([0xDD0D], lambda a: dd0d)
    m.mem.subscribe_to_read([0xDC01], lambda a: dc01)
    m.poke(S("taskParent") + OWNER, parent)
    m.poke(S("breakReq"), 0xFF)
    mpu = m.mpu
    mpu.sp = 0xFF
    for b in (RET >> 8, RET & 0xFF, status):
        m.push(b)
    mpu.a, mpu.x, mpu.y, mpu.pc = 0x11, 0x22, 0x33, S("nmiHandler")
    for _ in range(5000):
        if mpu.pc == RET:
            return "returned", m
        if mpu.pc == S("irqBrk"):
            return "irqBrk", m
        mpu.step()
    return "lost", m


where, m = nmi(0x01, 0x20)
check("timer NMI: frameService runs (colours written)", colours(m) == COLOURS, str(colours(m)))
check("timer NMI: returns with A, X, Y and SP as they were",
      where == "returned" and (m.mpu.a, m.mpu.x, m.mpu.y, m.mpu.sp) == (0x11, 0x22, 0x33, 0xFF),
      "%s a=%02x x=%02x y=%02x sp=%02x" % (where, m.mpu.a, m.mpu.x, m.mpu.y, m.mpu.sp))
where, m = nmi(0x00, 0x24)
check("RESTORE alone: nothing recorded, colours untouched, returns",
      where == "returned" and m.mem[m.S("breakReq")] == 0xFF and colours(m) == (0xEE,) * 4,
      "%s breakReq=$%02X" % (where, m.mem[m.S("breakReq")]))
where, m = nmi(0x00, 0x24, dc01=0x7F)
check("RUN/STOP+RESTORE: the display owner is marked in breakReq",
      where == "returned" and m.mem[m.S("breakReq")] == OWNER, "%s $%02X" % (where, m.mem[m.S("breakReq")]))
check("... and the pool task's saved I is cleared (it returns with I = 0)", not (m.mpu.p & 0x04),
      "p=$%02X" % m.mpu.p)
where, m = nmi(0x00, 0x24, dc01=0x7F, parent=0)
check("RUN/STOP+RESTORE on a shell: not marked", m.mem[m.S("breakReq")] == 0xFF)
where, m = nmi(0x01, 0x30)
check("an NMI that took a BRK's vector (B set) goes to irqBrk", where == "irqBrk", where)
check("... after the frame service ran", colours(m) == COLOURS, str(colours(m)))


# --- the raster test in irqHandler ---------------------------------------------------
def dispatch(d019):
    m = machine()
    m.mem.subscribe_to_read([0xD019], lambda a: d019)
    writes = []
    m.mem.subscribe_to_write([0xD019], lambda a, v: writes.append(v))
    mpu = m.mpu
    mpu.sp = 0xFF
    for b in (0x12, 0x34, 0x20):
        m.push(b)
    mpu.pc = m.S("irqHandler")
    stops = {m.S("rasterCommit"): "commit", m.S("irqNotVic"): "not raster"}
    for _ in range(5000):
        if mpu.pc in stops:
            return stops[mpu.pc], writes, colours(m)
        mpu.step()
    return "lost", writes, colours(m)


which, writes, cols = dispatch(0x70)
check("$D019 = $70 (no raster flag): the raster branch is skipped, $D019 not written",
      which == "not raster" and writes == [], "%s %s" % (which, writes))
which, writes, cols = dispatch(0xF1)
check("$D019 = $F1: the sprite commit runs, the acknowledgement writes $01",
      which == "commit" and writes == [0x01], "%s %s" % (which, writes))
check("... and the raster branch applies no colour (the NMI does)", cols == (0xEE,) * 4, str(cols))

# --- stackDma parks SP for the switch-in transfer --------------------------------------
m = mc.Machine(prg, reu, sym)
mpu = m.mpu
m.poke(m.S("saveSP"), 0xE0)
m.poke(0xFD, 2)
mpu.sp, mpu.y, mpu.pc = 0xF0, 0x91, m.S("stackDma")
sp_at_trigger = None
for _ in range(200):
    if mpu.pc == m.S("sdGo"):
        sp_at_trigger = mpu.sp
        break
    mpu.step()
check("switch-in: SP is parked at $0F before the transfer", sp_at_trigger == 0x0F, str(sp_at_trigger))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
