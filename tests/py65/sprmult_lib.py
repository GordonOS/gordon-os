"""py65 test of sprmult.lib: the schedule builder and the split hook.

Drives the library through its five public entries, exactly as a task and the
NMI would: place virtual sprites, call kSpriteVUpdate, then call the hook the
library registered -- once per event -- and read back the VIC writes and the
split it asks for. The expected schedule is modelled in Python from the
library's own constants.

Only the library is under test: sprInstall (a kernel routine) is stubbed with an
rts, and the kernel's sprite shadow is the one the test zeroes -- the library
must never write it, because the multiplexer publishes every band itself.

Usage: python tests/py65/sprmult_lib.py [root]
"""
import re
import os
import sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
K = {}
for l in open(ROOT + "/src/tasks/kernel-data.inc", encoding="utf-8"):
    m = re.match(r"\.const (\w+)\s*=\s*\$([0-9A-Fa-f]+)", l.strip())
    if m:
        K[m.group(1)] = int(m.group(2), 16)


def lib_consts():
    """The library's rules, read from its source -- never restated here."""
    txt = open(ROOT + "/src/libs/sprmult.asm", encoding="utf-8").read()
    out = {}
    for m in re.finditer(r"^\.const\s+(SPRM_\w+)\s*=\s*(\d+)", txt, re.M):
        out[m.group(1)] = int(m.group(2))
    return out


C = lib_consts()
VCOUNT, HW = C["SPRM_VCOUNT"], C["SPRM_HW"]
SPLITS, LEAD, MARGIN = C["SPRM_SPLITS"], C["SPRM_LEAD"], C["SPRM_MARGIN"]
SPR_H, YMIN = C["SPRM_SPR_H"], C["SPRM_YMIN"]
PUB = C["SPRM_PUB"]
ENT_POS, ENT_LOOK, ENT_HIDE, ENT_UPDATE, ENT_OFF = range(5)
Y0 = YMIN + 8
Y1 = Y0 + 100

image = open(ROOT + "/tasks-out/sprmultlib.bin", "rb").read()
ORIGIN = 0x5000
CODE = ORIGIN + 256                      # the entry table is the first thing in the body

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def machine():
    mem = ObservableMemory()
    for i, b in enumerate(image):
        mem[ORIGIN + i] = b
    mem[K["sprInstall"]] = 0x60          # rts: the kernel routine, stubbed
    mpu = MPU(memory=mem)
    return mpu, mem


def entry(mem, i):
    return mem[CODE + 2 * i] | mem[CODE + 2 * i + 1] << 8


def run_to(mpu, mem, addr, a=0, x=0, y=0, p=0x20, cap=200000):
    """A real jsr from $0200, so the routine's rts returns to $0203."""
    mem[0x0200], mem[0x0201], mem[0x0202], mem[0x0203] = 0x20, addr & 0xFF, addr >> 8, 0xEA
    mpu.pc, mpu.a, mpu.x, mpu.y, mpu.sp = 0x0200, a, x, y, 0xFF
    mpu.p = (p | 0x20) & ~0x04     # interrupts enabled; the CARRY is an argument here
    seen = 0
    while mpu.pc != 0x0203:
        mpu.step()
        seen += 1
        if seen > cap:
            raise SystemExit("sprmult_lib: $%04X did not return" % addr)
    return mpu


def call(mpu, mem, i, a=0, x=0, y=0, p=0x20):
    return run_to(mpu, mem, entry(mem, i), a=a, x=x, y=y, p=p)


def setup(mem, task=1, focus=1):
    mem[K["curTask"]] = task
    mem[K["kbFocus"]] = focus
    mem[K["splitLineLo"]] = 0
    mem[K["splitLineHi"]] = 0xff             # nothing asked for


def place(mpu, mem, v, xlo, ylo, xhi=0):
    call(mpu, mem, ENT_POS, a=xlo, x=v, y=ylo, p=(0x20 | (1 if xhi else 0)))


def event(mpu, mem, hook, ev):
    """Run one hook event and report (slot, x, y, colour, pointer) for each slot."""
    for i in range(16):
        mem[0xD000 + i] = 0xff               # a sentinel: nothing was written
    mem[0xD010] = 0
    mem[0xD015] = 0
    for i in range(8):
        mem[0xD027 + i] = 0xff
        mem[0x07F8 + i] = 0xff
    mem[K["splitLineHi"]] = 0xff
    run_to(mpu, mem, hook, a=0, x=ev)
    drawn = []
    for sl in range(HW):
        xl, yl = mem[0xD000 + 2 * sl], mem[0xD001 + 2 * sl]
        if xl != 0xff or yl != 0xff:
            x = xl + 256 * ((mem[0xD010] >> sl) & 1)
            drawn.append((sl, x, yl, mem[0xD027 + sl], mem[0x07F8 + sl]))
    asked = mem[K["splitLineLo"]] if mem[K["splitLineHi"]] == 0 else None
    return drawn, asked


def model(ys):
    """What sprVBuild must decide, rule for rule (sprmult.asm, `bgLoop`)."""
    ready = [0] * HW
    lines, first, placed = [], [], []          # per band: its line, its first entry
    vi = vk = 0
    order = sorted(range(VCOUNT), key=lambda v: ys[v])
    while vi < len(order):
        v = order[vi]
        y = ys[v]
        made = False                            # tmp3: its own band was created
        while True:
            slot = None
            if lines:
                for s in range(HW):
                    a = ready[s] + MARGIN
                    if a <= 0xFF and a <= lines[-1]:
                        slot = s
                        break
                if slot is not None:
                    ready[slot] = y + SPR_H
                    placed.append((v, slot))
                    vk += 1
                    vi += 1
                    break
                if made:                        # bgNo: roll the empty band back
                    lines.pop()
                    first.pop()
                    vi += 1
                    break
            if lines and (y - LEAD) <= lines[-1] + PUB:
                if made:                        # bgNo: roll the empty band back
                    lines.pop()
                    first.pop()
                vi += 1                         # bgNo: too close to the last band's
                break                           #   publish
            if len(lines) >= SPLITS:            # bgNo: no split left
                if made:
                    lines.pop()
                    first.pop()
                vi += 1
                break
            lines.append(y - LEAD)              # bgMake
            first.append(vk)
            made = True
    return lines, first, placed


# ---------------------------------------------------------------------------
# 1. one sprite: it is band 0, so the frame call publishes it and asks for
#    nothing
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
for i in range(39):
    mem[K["sprShadow"] + i] = 0
place(mpu, mem, 0, 100, Y0)
r = call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
check("VPos/VUpdate: C=0", not (r.p & 1))
hi = mem[K["taskHookHi"] + 1]
lo = mem[K["taskHookLo"] + 1]
check("VUpdate: the frame hook is registered for the calling slot",
      0x0200 <= (hi << 8 | lo) < 0x10000, hex(hi << 8 | lo))
hook = hi << 8 | lo
sh = K["sprShadow"]
check("VUpdate publishes nothing itself: the kernel's shadow is untouched",
      all(mem[sh + i] == 0 for i in range(39)), [mem[sh + i] for i in range(39)])

drawn, asked = event(mpu, mem, hook, 0)
check("frame call: the single sprite is drawn at its own position",
      drawn == [(0, 100, Y0, 0, 8)], drawn)
check("frame call: one band, so no split is asked for", asked is None, asked)
check("frame call: the enable mask is the one slot", mem[0xD015] == 0x01, mem[0xD015])

# ---------------------------------------------------------------------------
# 2. nine sprites: the first eight are band 0, the ninth is published by a split
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
for v in range(HW):
    place(mpu, mem, v, 100, Y0)                  # eight fill band 0
place(mpu, mem, HW, 150, Y1)                     # the ninth needs a band of its own
call(mpu, mem, ENT_LOOK, a=HW, x=9, y=0)         # colour 9, image 0
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
split1 = Y1 - LEAD
drawn, asked = event(mpu, mem, hook, 0)
check("frame call: band 0's eight sprites are drawn",
      sorted((x, y) for (_s, x, y, _c, _p) in drawn) == [(100, Y0)] * 8, drawn)
check("two bands: band 1's split is asked at y - LEAD", asked == split1, asked)

drawn, asked = event(mpu, mem, hook, 1)
check("split 1: the ninth sprite's x is written", drawn and drawn[0][1] == 150, drawn)
check("split 1: its y is written", drawn and drawn[0][2] == Y1, drawn)
check("split 1: its colour is written", drawn and drawn[0][3] == 9, drawn)
check("split 1: its pointer byte is written", drawn and drawn[0][4] == 8, drawn)
check("split 1: the band's slot is turned on", mem[0xD015] == 0x01, mem[0xD015])
check("split 1: the chain ends after the last band", asked is None, asked)

# ---------------------------------------------------------------------------
# 3. the ninth x bit: the frame call assembles $D010 from its own band, or a
#    sprite at x >= 256 is drawn 256 pixels to the left
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
place(mpu, mem, 0, 40, Y0, xhi=1)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
drawn, _asked = event(mpu, mem, hook, 0)
check("x >= 256 in band 0: the sprite is drawn at x + 256",
      drawn == [(0, 296, Y0, 0, 8)], drawn)
check("x >= 256 in band 0: $D010 has its slot's bit", mem[0xD010] == 0x01, mem[0xD010])

# ---------------------------------------------------------------------------
# 4. the real question: every sprite packed over the window
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
ys = [YMIN + 10 * i for i in range(VCOUNT)]       # 10 lines apart, as the demo lays out
for i, y in enumerate(ys):
    x = 24 + 8 * i                                # the top three need the ninth bit
    place(mpu, mem, i, x & 0xFF, y, xhi=(x >> 8) & 1)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]

lines, first, placed = model(ys)
check("the model makes a band where a slot cannot be reused", len(lines) >= 2, len(lines))

drawn, asked_all = [], []
for ev in range(len(lines)):                      # only the events it armed
    d, asked = event(mpu, mem, hook, ev)
    asked_all.append(asked)
    check("event %d publishes no slot twice" % ev,
          len(set(s for (s, _x, _y, _c, _p) in d)) == len(d), d)
    drawn += d

check("the splits asked for are the model's lines", asked_all[:-1] == lines[1:],
      "got %s want %s" % (asked_all[:-1], lines[1:]))
check("no two bands' publishes overlap: every line is clear of the one before",
      all(b - a > PUB for a, b in zip(lines, lines[1:])), lines)
check("the chain ends after the last split", asked_all[-1] is None, asked_all)

got = sorted((x, y) for (_s, x, y, _c, _p) in drawn)
want = sorted((24 + 8 * v, ys[v]) for (v, _s) in placed)
check("every sprite is drawn once, at its own position", got == want,
      "got %s\n     want %s" % (got, want))

# each band's slots are the model's, and its ninth-x bits come from its own plan
per_band = [placed[first[k]:first[k + 1] if k + 1 < len(first) else len(placed)]
            for k in range(len(first))]
for ev, band in enumerate(per_band):
    d, _asked = event(mpu, mem, hook, ev)
    got = sorted((s, x, y) for (s, x, y, _c, _p) in d)
    want = sorted((s, 24 + 8 * v, ys[v]) for (v, s) in band)
    check("band %d's slots and positions are the model's" % ev, got == want,
          "got %s\n     want %s" % (got, want))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
