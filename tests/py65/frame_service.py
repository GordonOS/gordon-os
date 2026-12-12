"""py65: the frame service -- CIA #2's NMI frame timer, the NMI handler, and the raster test.

* frmTimerInit (boot) measures the last raster line on a simulated PAL, NTSC and first-
  NTSC VIC, loads the matching period (latch = frame cycles - 1), sets the on-time limit,
  and starts the timer (CRA = $11) on the fire line (PAL 300, NTSC 13) with the NMI
  enabled with timer B's (the splits) ($DD0D = $83).
* frameService writes the display owner's four colours (taskGfxBorder/Bg0/Bg1/Bg2) to
  $D020-$D023 and clears gfxColorPending -- only while the timer says the NMI is on
  time ($DD05 >= frmOnTimeHi); late, it writes nothing and leaves the flag. With no
  display owner it clears the flag and writes nothing.
* nmiHandler: the timer flag runs frameService and returns with A, X, Y as they were;
  RESTORE with RUN/STOP held marks the display owner in breakReq and clears I in the
  saved status of a task interrupted in the pool; a pushed status with B set (an NMI
  that took a BRK's vector) goes to irqBrk.
* frameScroll, from frameService every on-time frame, applies the DISPLAYED task's own
  frame state (taskFineD011/taskFineD016/taskHookLo/taskHookHi, one entry per slot):
  the low four bits of $D011/$D016 from its fine-scroll entries (a slot that never set
  them has the standard ones, $B / $8); with no display owner the standard ones.
  $D011's display enable, bitmap and extended-colour bits and $D016's multicolour bit
  are kept. A late frame writes nothing.
* The frame hook, last in frameService: called while the displayed task is ALIVE,
  PAUSED or SLEEPING with taskHookHi set, after the colours, with decimal mode off;
  not without an address, for a dead or swapped task, or on a late frame. Two tasks'
  hooks: only the displayed one's runs. fineReset (slot reuse, through clearKArgShadow)
  and fineResetEv (eviction) put the slot back to the standard values and no hook, and
  leave other slots alone; nmiHandler returns A, X, Y intact after a hook that
  clobbers them.
* Raster splits (frame-split.inc): splitArm turns the line a hook asked for into a
  timer B count (A_now - T0 + L x cycles-per-line) on PAL, NTSC and the first NTSC VIC,
  starts timer B one-shot ($19) and takes the request back ($FF); a line already
  reached, or under SA_MIN (128) cycles away, arms no timer: splitArm waits for the
  line before it in $D012 and calls the hook with the next event itself; on line 256
  and on it ends the chain. No request starts nothing. A timer B NMI calls the displayed task's
  hook with the next event number, and not when the display has changed hands; a
  frame hook's request arms timer B. splitGate waits while a split is under 1,280
  cycles away.
* The frame service counts frameCount every frame, late or not, and runs the sprite
  commit when on time: the shadow is published, a late frame or a raised sprBusy
  publishes nothing (the fine scroll still applies). irqHandler has no VIC branch.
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
    check("%s: the NMI is enabled on A's and B's underflows" % name, m.mem[0xDD0D] == 0x83, "$%02X" % m.mem[0xDD0D])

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


# --- frameScroll: the displayed task's fine scroll -------------------------------------
def scroll(focus, d011, d016, timer_hi=0x4C, set_slot=OWNER):
    m = machine(timer_hi=timer_hi, focus=focus, pending=0)
    m.poke(m.S("taskFineD011") + set_slot, 0x05)   # Y fine scroll 5, 24 rows
    m.poke(m.S("taskFineD016") + set_slot, 0x03)   # X fine scroll 3, 38 columns
    m.mem[0xD011], m.mem[0xD016] = d011, d016
    m.run(m.S("frameService"))
    return m.mem[0xD011], m.mem[0xD016]


r = scroll(OWNER, 0x3B, 0xD8)
check("the task displayed: its bits, multicolour and the display kept ($35/$D3)", r == (0x35, 0xD3),
      "$%02X/$%02X" % r)
r = scroll(OWNER, 0x2B, 0xC8)
check("... with the display blanked (a switch in progress), it stays blank ($25/$C3)", r == (0x25, 0xC3),
      "$%02X/$%02X" % r)
r = scroll(1, 0x3D, 0xC3)
check("another task displayed, which never set its own: the standard bits ($3B/$C8)", r == (0x3B, 0xC8),
      "$%02X/$%02X" % r)
r = scroll(0xFF, 0x3D, 0xC3)
check("nothing displayed: the standard bits", r == (0x3B, 0xC8), "$%02X/$%02X" % r)
r = scroll(OWNER, 0x3B, 0xC8, timer_hi=0x40)
check("a late frame writes neither register", r == (0x3B, 0xC8), "$%02X/$%02X" % r)

# --- the frame hook ------------------------------------------------------------------
HOOK, HOOK2, STUB = 0x6100, 0x6140, 0x6200
#  The hook: count the call, keep $D020 as it saw it, keep 9 + 1 (decimal: $10), and
#  clobber A, X and Y.
HOOK_CODE = [0xEE, 0x80, 0x61,            # inc $6180
             0xAD, 0x20, 0xD0,            # lda $d020
             0x8D, 0x81, 0x61,            # sta $6181
             0xA9, 0x09, 0x18, 0x69, 0x01,  # lda #9 / clc / adc #1
             0x8D, 0x82, 0x61,            # sta $6182
             0xA9, 0x00, 0xAA, 0xA8,      # lda #0 / tax / tay
             0x60]                        # rts


def hooked(m, state=1, hi=HOOK >> 8, slot=OWNER):
    for i, b in enumerate(HOOK_CODE):
        m.poke(HOOK + i, b)
    for i, b in enumerate([0xEE, 0x83, 0x61, 0x60]):   # the other task's: inc $6183 / rts
        m.poke(HOOK2 + i, b)
    m.poke(0x6180, 0)
    m.poke(0x6183, 0)
    m.poke(m.S("taskState") + slot, state)
    m.poke(m.S("taskHookLo") + slot, HOOK & 0xFF)
    m.poke(m.S("taskHookHi") + slot, hi)
    m.poke(m.S("taskState") + 5, 1)                   # slot 5: another task with a hook
    m.poke(m.S("taskHookLo") + 5, HOOK2 & 0xFF)
    m.poke(m.S("taskHookHi") + 5, HOOK2 >> 8)


def hook_run(state=1, hi=HOOK >> 8, focus=OWNER, timer_hi=0x4C, decimal=False):
    m = machine(timer_hi=timer_hi, focus=focus)
    hooked(m, state, hi)
    for i, b in enumerate([0xF8, 0x4C, m.S("frameService") & 0xFF, m.S("frameService") >> 8]):
        m.poke(STUB + i, b)                   # sed / jmp frameService
    m.run(STUB if decimal else m.S("frameService"))
    return m, m.mem[0x6180]


m, n = hook_run(decimal=True)
check("hook: the displayed task's is called once, the other's not", n == 1 and m.mem[0x6183] == 0,
      "%d %d" % (n, m.mem[0x6183]))
check("hook: after the colours (it sees the new border)", m.mem[0x6181] == COLOURS[0], "$%02X" % m.mem[0x6181])
check("hook: decimal mode off (9 + 1 = $0A)", m.mem[0x6182] == 0x0A, "$%02X" % m.mem[0x6182])
for state, want in ((2, 1), (3, 1), (0, 0), (4, 0)):
    m, n = hook_run(state=state)
    check("hook: task state %d -> %s" % (state, "called" if want else "not called"), n == want, str(n))
m, n = hook_run(focus=5)
check("hook: the other task displayed: its hook, not this one's", n == 0 and m.mem[0x6183] == 1,
      "%d %d" % (n, m.mem[0x6183]))
m, n = hook_run(hi=0)
check("hook: not called with taskHookHi = 0", n == 0, str(n))
m, n = hook_run(timer_hi=0x40)
check("hook: not called on a late frame", n == 0, str(n))
for label, entry, x, evict in (("slot reuse (clearKArgShadow)", "clearKArgShadow", OWNER, None),
                               ("eviction (fineResetEv)", "fineResetEv", 0, OWNER)):
    m = machine()
    hooked(m)
    m.poke(m.S("taskFineD011") + OWNER, 0x05)
    m.poke(m.S("taskFineD016") + OWNER, 0x03)
    if evict is not None:
        m.poke(m.S("dlEvictBest"), evict)
    m.run(m.S(entry), x=x)
    got = tuple(m.mem[m.S(t) + OWNER] for t in ("taskFineD011", "taskFineD016", "taskHookHi"))
    check("frame state: %s resets the slot ($0B, $08, no hook) and keeps slot 5's hook" % label,
          got == (0x0B, 0x08, 0) and m.mem[m.S("taskHookHi") + 5] == HOOK2 >> 8,
          "$%02X $%02X $%02X / $%02X" % (got + (m.mem[m.S("taskHookHi") + 5],)))
for t, want in (("taskFineD011", 0x0B), ("taskFineD016", 0x08), ("taskHookHi", 0)):
    m = machine()
    vals = set(m.mem[m.S(t) + i] for i in range(m.slots()))
    check("frame state: %s starts as $%02X in every slot" % (t, want), vals == {want}, str(vals))


# --- raster splits (frame-split.inc) ---------------------------------------------------
def arm(std, a_now, line, hi=0):
    m = machine()
    S = m.S
    m.poke(S("frmStandard"), std)
    m.mem.subscribe_to_read([0xDD04], lambda a: a_now & 0xFF)
    m.mem.subscribe_to_read([0xDD05], lambda a: a_now >> 8)
    m.poke(S("splitLineLo"), line)
    m.poke(S("splitLineHi"), hi)
    m.mem[0xDD06] = m.mem[0xDD07] = m.mem[0xDD0F] = 0
    m.run(S("splitArm"))
    return m.mem[0xDD06] | m.mem[0xDD07] << 8, m.mem[0xDD0F], m.mem[S("splitLineHi")]


LEAD = 4                                      # FT_SPLIT_LEAD in frame-timer.inc
for std, cyc, t0, name in ((0, 63, 19655 - 12 * 63, "PAL"), (1, 65, 17094 + 13 * 65, "NTSC"),
                           (2, 64, 16767 + 13 * 64, "first NTSC")):
    t0 += LEAD * cyc - 40
    want = 15000 - t0 + 100 * cyc
    cnt, crb, hi = arm(std, 15000, 100)
    check("split: %s, line 100 at timer A 15000 -> timer B %d, started one-shot, request taken"
          % (name, want), (cnt, crb, hi) == (want, 0x19, 0xFF), "%d $%02X $%02X" % (cnt, crb, hi))
SA_MIN = 128                                  # frame-split.inc: the shortest count armed
NEAR_HOOK = [0x8E, 0x85, 0x61,                # stx $6185 (the event)
             0xEE, 0x80, 0x61,                # inc $6180
             0x60]


def near(a_now, line, d012_seq, d011=0, event=4):
    """splitArm for a line too near to arm: the hook from this NMI, or nothing."""
    m = machine()
    S = m.S
    for i, b in enumerate(NEAR_HOOK):
        m.poke(HOOK + i, b)
    m.poke(0x6180, 0); m.poke(0x6185, 0xEE)
    m.poke(S("taskState") + OWNER, 1)
    m.poke(S("taskHookLo") + OWNER, HOOK & 0xFF)
    m.poke(S("taskHookHi") + OWNER, HOOK >> 8)
    m.poke(S("splitOwner"), OWNER)
    m.poke(S("splitEvent"), event)
    m.mem.subscribe_to_read([0xDD04], lambda a: a_now & 0xFF)
    m.mem.subscribe_to_read([0xDD05], lambda a: a_now >> 8)
    reads = []
    m.mem.subscribe_to_read([0xD012], lambda a: reads.append(1) or d012_seq[min(len(reads), len(d012_seq)) - 1])
    m.mem.subscribe_to_read([0xD011], lambda a: d011)
    m.poke(S("splitLineLo"), line)
    m.poke(S("splitLineHi"), 0)
    m.mem[0xDD06] = m.mem[0xDD07] = m.mem[0xDD0F] = 0
    m.run(S("splitArm"))
    return m.mem[0x6180], m.mem[0x6185], m.mem[0xDD0F], len(reads)


t0 = 19655 - 12 * 63 + LEAD * 63 - 40
calls, ev, crb, n = near(2000, 100, [120])
check("split: a line already reached arms no timer; the hook runs from this NMI, event 5 after 4",
      (calls, ev, crb) == (1, 5, 0), "%d %d $%02X" % (calls, ev, crb))
for ahead in (1, SA_MIN - 1):                 # due before this NMI could reach its rti
    calls, ev, crb, n = near(t0 - 100 * 63 + ahead, 100, [96, 97, 98, 99])
    check("split: a line %d cycles ahead: no timer (no second NMI on top of this one); waits for "
          "line 99 in $D012 (the way to the hook takes a line), then the hook, event 5" % ahead,
          (calls, ev, crb, n) == (1, 5, 0, 4), "%d %d $%02X %d reads" % (calls, ev, crb, n))
calls, ev, crb, n = near(2000, 100, [100])
check("split: the line itself in $D012 -- the hook at once", (calls, ev, crb, n) == (1, 5, 0, 1),
      "%d %d $%02X %d" % (calls, ev, crb, n))
calls, ev, crb, n = near(2000, 250, [4], d011=0x9B)
check("split: on line 256 and on, a near line ends the chain (no hook, no timer)",
      (calls, crb) == (0, 0), "%d $%02X" % (calls, crb))
for ahead in (SA_MIN, 255, 256):              # far enough: armed as asked
    cnt, crb, hi = arm(0, t0 - 100 * 63 + ahead, 100)
    check("split: a line %d cycles ahead is armed as asked" % ahead,
          (cnt, crb, hi) == (ahead, 0x19, 0xFF), "%d $%02X $%02X" % (cnt, crb, hi))
cnt, crb, hi = arm(0, 15000, 100, hi=0xFF)
check("split: no request starts nothing", crb == 0, "$%02X" % crb)

EVENT_HOOK = [0x8E, 0x85, 0x61,           # stx $6185 (the event)
              0xEE, 0x80, 0x61,           # inc $6180
              0x60]


def split_nmi(focus, owner, event):
    m = machine(focus=focus)
    S = m.S
    for i, b in enumerate(EVENT_HOOK):
        m.poke(HOOK + i, b)
    m.poke(0x6180, 0); m.poke(0x6185, 0xEE)
    m.poke(S("taskState") + OWNER, 1)
    m.poke(S("taskHookLo") + OWNER, HOOK & 0xFF)
    m.poke(S("taskHookHi") + OWNER, HOOK >> 8)
    m.poke(S("splitOwner"), owner)
    m.poke(S("splitEvent"), event)
    m.mem.subscribe_to_read([0xDD0D], lambda a: 0x02)
    mpu = m.mpu
    mpu.sp = 0xFF
    for b in (RET >> 8, RET & 0xFF, 0x20):
        m.push(b)
    mpu.pc = S("nmiHandler")
    for _ in range(5000):
        if mpu.pc == RET:
            break
        mpu.step()
    return m.mem[0x6180], m.mem[0x6185], mpu.pc == RET


calls, ev, back = split_nmi(OWNER, OWNER, 1)
check("split NMI: the displayed task's hook, event 2 after 1, and the NMI returns",
      (calls, ev, back) == (1, 2, True), "%d %d %s" % (calls, ev, back))
calls, ev, back = split_nmi(1, OWNER, 1)
check("split NMI: another screen since the frame -- no hook", calls == 0 and back, "%d %s" % (calls, back))

#  The frame hook asks for line 100: timer B starts.
m = machine(timer_hi=0x4C, focus=OWNER, pending=0)
ASK = [0xA9, 100, 0x8D, m.S("splitLineLo") & 0xFF, m.S("splitLineLo") >> 8,   # lda #100 / sta splitLineLo
       0xA9, 0x00, 0x8D, m.S("splitLineHi") & 0xFF, m.S("splitLineHi") >> 8,  # lda #0 / sta splitLineHi
       0x60]
for i, b in enumerate(ASK):
    m.poke(HOOK + i, b)
m.poke(m.S("taskState") + OWNER, 1)
m.poke(m.S("taskHookLo") + OWNER, HOOK & 0xFF)
m.poke(m.S("taskHookHi") + OWNER, HOOK >> 8)
m.mem.subscribe_to_read([0xDD04], lambda a: 0x98)
m.mem[0xDD0F] = 0
m.run(m.S("timerNmi"), a=0x01)
check("split: a frame hook's request starts timer B", m.mem[0xDD0F] == 0x19, "$%02X" % m.mem[0xDD0F])

#  splitGate: timer B running at 2 x 256 cycles, then 9 x 256: one wait, then on.
m = machine()
reads = []
m.mem.subscribe_to_read([0xDD0F], lambda a: 0x19)
m.mem.subscribe_to_read([0xDD07], lambda a: reads.append(1) or (0x02 if len(reads) < 3 else 0x09))
m.run(m.S("splitGate"))
check("splitGate: waits while the split is under 1,280 cycles away, then goes on", len(reads) == 3, str(len(reads)))
m = machine()
reads = []
m.mem.subscribe_to_read([0xDD0F], lambda a: 0x08)
m.mem.subscribe_to_read([0xDD07], lambda a: reads.append(1) or 0)
m.run(m.S("splitGate"))
check("splitGate: no split armed -- no wait", reads == [], str(len(reads)))


# --- nmiHandler ----------------------------------------------------------------------
def nmi(dd0d, status, dc01=0xFF, parent=1, hook=False):
    m = machine()
    S = m.S
    if hook:
        hooked(m)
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
where, m = nmi(0x01, 0x20, hook=True)
check("timer NMI with a hook that clobbers A, X, Y: it ran, and they come back",
      m.mem[0x6180] == 1 and where == "returned" and (m.mpu.a, m.mpu.x, m.mpu.y, m.mpu.sp) == (0x11, 0x22, 0x33, 0xFF),
      "%d %s a=%02x x=%02x y=%02x" % (m.mem[0x6180], where, m.mpu.a, m.mpu.x, m.mpu.y))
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


# --- the sprite commit and frameCount, from the frame service (V3) ---------------------
def commit_run(timer_hi=0x4C, busy=0):
    m = machine(timer_hi=timer_hi, pending=0)
    S = m.S
    m.poke(S("sprShEnable"), 0x01)            # sprite 0 enabled
    m.poke(S("sprPubMask"), 0xFF)             # a display owner is installed
    m.poke(S("sprShReg"), 0x55)               # sprite 0's x
    m.poke(S("sprBusy"), busy)
    m.poke(S("sprFrameCount"), 7)
    m.poke(S("taskFineD016") + OWNER, 0x03)
    m.mem[0xD000], m.mem[0xD015], m.mem[0xD016] = 0xEE, 0, 0xC8
    m.run(S("frameService"))
    return m.mem[S("sprFrameCount")], m.mem[0xD000], m.mem[0xD015], m.mem[0xD016]


fc, x0, en, d016 = commit_run()
check("on time: frameCount +1, the shadow published ($D000 = $55, $D015 = $01)",
      (fc, x0, en) == (8, 0x55, 0x01), "%d $%02X $%02X" % (fc, x0, en))
fc, x0, en, d016 = commit_run(timer_hi=0x40)
check("late: frameCount still +1, nothing published", (fc, x0, en) == (8, 0xEE, 0), "%d $%02X $%02X" % (fc, x0, en))
fc, x0, en, d016 = commit_run(busy=1)
check("sprBusy set: frameCount +1, the commit skipped, the fine scroll still applied",
      (fc, x0, en, d016 & 0x0F) == (8, 0xEE, 0, 0x03), "%d $%02X $%02X $%02X" % (fc, x0, en, d016))


def irq_path(d019):
    m = machine()
    m.mem.subscribe_to_read([0xD019], lambda a: d019)
    writes = []
    m.mem.subscribe_to_write([0xD019], lambda a, v: writes.append(v))
    mpu = m.mpu
    mpu.sp = 0xFF
    for b in (0x12, 0x34, 0x20):
        m.push(b)
    mpu.pc = m.S("irqHandler")
    stops = {m.S("spriteCommit"): "commit", m.S("irqResume"): "resumed"}
    for _ in range(5000):
        if mpu.pc in stops:
            return stops[mpu.pc], writes
        mpu.step()
    return "lost", writes


which, writes = irq_path(0xF1)
check("irqHandler: no VIC branch -- a raster flag neither commits nor is acknowledged",
      which == "resumed" and writes == [], "%s %s" % (which, writes))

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
