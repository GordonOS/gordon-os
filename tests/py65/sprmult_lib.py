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
MIN_LEAD = C["SPRM_MIN_LEAD"]
ENT_POS, ENT_LOOK, ENT_HIDE, ENT_UPDATE, ENT_OFF = range(5)
Y0 = YMIN + 8
Y1 = Y0 + 100

# the demo's starting lattice and its crowded-but-legal limit, from its source
DEMO = open(ROOT + "/src/tasks/dynamic/sprmult.inc", encoding="utf-8").read()
D = {m.group(1): int(m.group(2))
     for m in re.finditer(r"^\.const\s+(SPRM_\w+)\s*=\s*(\d+)", DEMO, re.M)}
LATTICE = [int(v) for v in re.findall(r"\d+", DEMO.split("sprmYTab:")[1].split("\n\n")[0])]
REUSE = D["SPRM_REUSE"]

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


def draw_frame(mpu, mem, hook, cap=SPLITS + 1):
    """Run the frame call and every split it asks for.

    Returns the drawn list (slot, x, y, colour, pointer) and the band count. A
    hook asks for the next split by writing splitLineLo and clearing
    splitLineHi, so "nothing asked" is the end of the chain.
    """
    drawn, ev = [], 0
    while ev < cap:
        d, asked = event(mpu, mem, hook, ev)
        drawn += d
        ev += 1
        if asked is None:
            break
    return drawn, ev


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
            if len(lines) >= SPLITS:            # bgNo: no split left
                if made:
                    lines.pop()
                    first.pop()
                vi += 1
                break
            #  bgMake: the first band gets y - LEAD; a later one the earliest line
            #  that both clears the band above (PUB) and has a slot free
            #  (min(ready) + MARGIN), and never less than MIN_LEAD above its sprite
            if lines:
                want = max(lines[-1] + PUB, min(ready) + MARGIN)
                if want > y - MIN_LEAD:
                    if made:
                        lines.pop()
                        first.pop()
                    vi += 1
                    break
            else:
                want = y - LEAD
            lines.append(want)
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
#  the second band's line is the earliest that clears band 0's publish AND has a
#  free slot: eight sprites at Y0 keep every slot busy until Y0 + SPR_H
split1 = max((Y0 - LEAD) + PUB, Y0 + SPR_H + MARGIN)
drawn, asked = event(mpu, mem, hook, 0)
check("frame call: band 0's eight sprites are drawn",
      sorted((x, y) for (_s, x, y, _c, _p) in drawn) == [(100, Y0)] * 8, drawn)
check("two bands: band 1's split is the earliest line that has a free slot",
      asked == split1, (asked, split1))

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
      all(b - a >= PUB for a, b in zip(lines, lines[1:])), lines)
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

# ---------------------------------------------------------------------------
# 5. the demo's own layouts, and the limit its guard keeps it inside
#    The multiplexer cannot draw nine sprites inside one 38-line window (eight
#    slots is the hardware limit and a slot cannot be reused sooner), so the demo
#    checks for that and falls back. These are the shapes it can be in: its
#    starting lattice, and the worst legal one -- eight on one line and eight on
#    another, which must come out as two bands of eight.
# ---------------------------------------------------------------------------
#  the demo starts in two rows of eight, staggered in x, so no two balls begin
#  inside one another's box -- a pit that started interpenetrated would spend its
#  first frames separating instead of bouncing
LAT_X = [int(v) for v in re.findall(r"\d+", DEMO.split("sprmXTab:")[1].split("\n")[0])]
check("the demo's lattice is 16 balls inside the play area",
      len(LATTICE) == VCOUNT and len(LAT_X) == 8
      and min(LATTICE) >= YMIN and max(LATTICE) <= 229, LATTICE)
check("no two balls start inside one another's box",
      all(abs(LAT_X[i % 8] + 18 * (i // 8) - LAT_X[j % 8] - 18 * (j // 8)) >= D["SPRM_BW"]
          or abs(LATTICE[i] - LATTICE[j]) >= D["SPRM_BH"]
          for i in range(VCOUNT) for j in range(i + 1, VCOUNT)))

CASES = [
    ("start lattice", LATTICE),
    ("eight and eight, 40 lines apart",
     [YMIN] * 8 + [YMIN + 40] * 8),
    ("eight and eight, exactly one window apart",
     [YMIN] * 8 + [YMIN + REUSE] * 8),
]
for name, ys in CASES:
    mpu, mem = machine()
    setup(mem)
    xs = [24 + 16 * i for i in range(VCOUNT)]
    for i, y in enumerate(ys):
        place(mpu, mem, i, xs[i] & 0xFF, y, xhi=(xs[i] >> 8) & 1)
    call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
    hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
    drawn, bands = draw_frame(mpu, mem, hook)
    check("%s: all %d sprites drawn, in %d bands" % (name, VCOUNT, bands),
          len(drawn) == VCOUNT, len(drawn))
    got = sorted((x, y) for (_s, x, y, _c, _p) in drawn)
    check("%s: every one at its own position" % name,
          got == sorted((xs[i], ys[i]) for i in range(VCOUNT)),
          "got %s" % (got,))

# ---------------------------------------------------------------------------
#  A sprite drawn past line 255 keeps its slot busy for the rest of the frame
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
place(mpu, mem, 0, 100, 236)                 # drawn on 236-256: its end wraps a byte
place(mpu, mem, 1, 140, 250)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
drawn, _b = draw_frame(mpu, mem, hook)
check("y 236 and y 250: both drawn, in two different slots",
      len(drawn) == 2 and drawn[0][0] != drawn[1][0], drawn)

# ---------------------------------------------------------------------------
#  kSpriteVOff from a task that does not own the multiplexer leaves it alone
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
for i in range(4):
    place(mpu, mem, i, 40 + 30 * i, Y0 + 30 * i)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
mem[K["taskHookHi"] + 2], mem[K["taskHookLo"] + 2] = 0x12, 0x34
setup(mem, task=2, focus=1)
call(mpu, mem, ENT_OFF)
check("kSpriteVOff from another task: only its own hook comes out",
      mem[K["taskHookHi"] + 2] == 0 and mem[K["taskHookHi"] + 1] == hook >> 8)
setup(mem, task=1, focus=1)
drawn, _b = draw_frame(mpu, mem, hook)
check("kSpriteVOff from another task: the owner's four sprites are still drawn",
      len(drawn) == 4, len(drawn))
call(mpu, mem, ENT_OFF)
drawn, _b = draw_frame(mpu, mem, hook)
check("kSpriteVOff from the owner: nothing is drawn", len(drawn) == 0, len(drawn))

# ---------------------------------------------------------------------------
#  A second kSpriteVUpdate before the frame call does not touch the waiting plan
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
place(mpu, mem, 0, 100, 100)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
place(mpu, mem, 1, 160, 150)                 # a new sprite: only a build schedules it
carry = call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0).p & 1
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
drawn, _b = draw_frame(mpu, mem, hook)
check("two updates before one frame call: C=0, and the frame shows the first plan",
      not carry and [(d[1], d[2]) for d in drawn] == [(100, 100)], drawn)
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)
drawn, _b = draw_frame(mpu, mem, hook)
check("...and the update after that frame call schedules the new sprite",
      sorted((d[1], d[2]) for d in drawn) == [(100, 100), (160, 150)], drawn)

# ---------------------------------------------------------------------------
#  An idle kSpriteVUpdate must leave the frame hook in
#    taskHookLo/Hi is what the NMI enters, and the hook itself asks for the split
#    that arms the next band -- so a hook that is out while the sort runs loses
#    every band of that frame, not one publish. The routine is called once per
#    frame with the SAME chain, so that path must touch neither the chain nor the
#    hook: the only dark window is the registration at the end, a few instructions.
# ---------------------------------------------------------------------------
mpu, mem = machine()
setup(mem)
place(mpu, mem, 0, 100, 100)
mem[0xF5], mem[0xF6] = 0x00, 0x40            # kPtr = $4000: the task's own hook
call(mpu, mem, ENT_UPDATE, a=0, x=0, y=0)    # the chain changes, so it is published
hook = mem[K["taskHookHi"] + 1] << 8 | mem[K["taskHookLo"] + 1]
check("VUpdate with a chain: the library hook is registered", hook != 0, hook)

ent = entry(mem, ENT_UPDATE)
mem[0x0200], mem[0x0201], mem[0x0202], mem[0x0203] = 0x20, ent & 0xFF, ent >> 8, 0xEA
mpu.pc, mpu.a, mpu.x, mpu.y, mpu.sp, mpu.p = 0x0200, 0, 0, 0, 0xFF, 0x20
dark = longest = steps = 0
while mpu.pc != 0x0203:
    mpu.step()
    steps += 1
    if steps > 200000:
        raise SystemExit("sprmult_lib: the second kSpriteVUpdate did not return")
    dark = dark + 1 if mem[K["taskHookHi"] + 1] == 0 else 0
    longest = max(longest, dark)
check("an unchanged chain never leaves the frame hook out for the sort",
      longest <= 8, "%d steps out of %d" % (longest, steps))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
