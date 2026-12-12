"""py65 test of the sprmult demo's ball-against-ball collisions.

Runs the demo's own sprmHit on hand-placed pairs, then its whole physics step
(sprmTick) for 3,000 frames from the start lattice, with kSpriteVPos stubbed.

  * side by side: resolved in x -- x velocities exchanged, y velocities kept,
    the boxes pushed apart in x;
  * one above the other: the same in y;
  * overlapping but already separating: pushed apart, velocities kept;
  * closing decided by the VELOCITIES alone, whatever the position fractions;
  * in the long run, no pair stays overlapped for more than two frames in a row
    (a pair that does is passing through), and no ball leaves the play area.

The demo binary is the build's "check" variant (origin $5200), which is the
variant tools/assemble-tasks.sym describes.
"""
import os
import re
import sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
K = {}
for f in ("/src/tasks/kernel-data.inc", "/src/kernel/jumptable.inc"):
    for line in open(ROOT + f, encoding="utf-8"):
        m = re.match(r"\.const (\w+)\s*=\s*\$([0-9A-Fa-f]+)", line.strip())
        if m:
            K[m.group(1)] = int(m.group(2), 16)
S = {}
for line in open(ROOT + "/tools/assemble-tasks.sym", encoding="utf-8", errors="replace"):
    m = re.match(r"\s*\.label\s+(sprm\w+)=\$([0-9a-fA-F]+)", line)
    if m:
        S[m.group(1)] = int(m.group(2), 16)
DEMO = open(ROOT + "/src/tasks/dynamic/sprmult.inc", encoding="utf-8").read()
D = {m.group(1): int(m.group(2))
     for m in re.finditer(r"^\.const\s+(SPRM_\w+)\s*=\s*(\d+)", DEMO, re.M)}
N, BW, BH = D["SPRM_BALLS"], D["SPRM_BW"], D["SPRM_BH"]
ORIGIN = 0x5200
image = open(ROOT + "/tasks-out/temp/sprmult.check.bin", "rb").read()
assert S["sprmult"] == ORIGIN + 256, "assemble-tasks.sym is not the check variant"

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    fails += 0 if cond else 1


mem = ObservableMemory()
for i, b in enumerate(image):
    mem[ORIGIN + i] = b
mem[K["kSpriteVPos"]] = 0x60                 # rts: the library calls, stubbed
mem[K["kSpriteVLook"]] = 0x60
mpu = MPU(memory=mem)


def run(addr, until=0x0203, cap=400000):
    mem[0x0200], mem[0x0201], mem[0x0202] = 0x20, addr & 0xFF, addr >> 8
    mem[0x0203] = 0xEA
    mpu.pc, mpu.sp, mpu.p = 0x0200, 0xFF, 0x24
    for _ in range(cap):
        if mpu.pc == until:
            return
        mpu.step()
    raise SystemExit("sprmult_collide: $%04X did not return" % addr)


def s8(v):
    return v - 256 if v & 0x80 else v


def put(i, x, y, vx, vy, xf=0, yf=0):
    """x, y integer positions; vx, vy in px/frame (floats); xf/yf position fractions."""
    mem[S["sprmXL"] + i], mem[S["sprmXH"] + i], mem[S["sprmXF"] + i] = x & 0xFF, x >> 8, xf
    mem[S["sprmYI"] + i], mem[S["sprmYF"] + i] = y, yf
    v = int(round(vx * 256)) & 0xFFFFFF
    mem[S["sprmVxF"] + i], mem[S["sprmVxL"] + i], mem[S["sprmVxH"] + i] = v & 0xFF, v >> 8 & 0xFF, v >> 16
    v = int(round(vy * 256)) & 0xFFFF
    mem[S["sprmVyF"] + i], mem[S["sprmVyI"] + i] = v & 0xFF, v >> 8


def get(i):
    x = mem[S["sprmXL"] + i] | mem[S["sprmXH"] + i] << 8
    vx = mem[S["sprmVxF"] + i] | mem[S["sprmVxL"] + i] << 8 | mem[S["sprmVxH"] + i] << 16
    vx = (vx - (1 << 24) if vx & 0x800000 else vx) / 256
    vy = mem[S["sprmVyF"] + i] | mem[S["sprmVyI"] + i] << 8
    vy = (vy - (1 << 16) if vy & 0x8000 else vy) / 256
    return x, mem[S["sprmYI"] + i], vx, vy


def hit(a, b):
    mem[S["sprmI"]], mem[S["sprmJ"]] = 0, 1
    put(0, *a)
    put(1, *b)
    run(S["sprmHit"])
    return get(0), get(1)


# --- side by side, closing in x ---
(xi, yi, vxi, vyi), (xj, yj, vxj, vyj) = hit((100, 100, 1.5, 0.25), (118, 102, -1.0, -0.5))
check("side by side, closing: x velocities exchanged, y velocities kept",
      (vxi, vxj, vyi, vyj) == (-1.0, 1.5, 0.25, -0.5), (vxi, vxj, vyi, vyj))
check("side by side: pushed apart in x (|dx| >= %d), y unchanged" % BW,
      abs(xj - xi) >= BW and (yi, yj) == (100, 102), (xi, xj, yi, yj))

# --- one above the other, closing in y ---
(xi, yi, vxi, vyi), (xj, yj, vxj, vyj) = hit((100, 100, 0.5, 1.5), (104, 116, -0.25, -1.0))
check("one above the other, closing: y velocities exchanged, x velocities kept",
      (vyi, vyj, vxi, vxj) == (-1.0, 1.5, 0.5, -0.25), (vyi, vyj, vxi, vxj))
check("one above the other: pushed apart in y (|dy| >= %d), x unchanged" % BH,
      abs(yj - yi) >= BH and (xi, xj) == (100, 104), (xi, xj, yi, yj))

# --- overlapping but separating: no exchange ---
(xi, yi, vxi, vyi), (xj, yj, vxj, vyj) = hit((100, 100, -1.0, 0.0), (118, 100, 1.5, 0.0))
check("side by side, separating: velocities kept, pushed apart",
      (vxi, vxj) == (-1.0, 1.5) and abs(xj - xi) >= BW, (xi, xj, vxi, vxj))

# --- the closing test reads the velocities, not the position fractions ---
#  I is left of J and slower (1.25 against 1.75): they are separating. Position
#  fractions chosen so a test on them would borrow and call it closing.
(xi, yi, vxi, vyi), (xj, yj, vxj, vyj) = hit((100, 100, 1.25, 0.0, 0x00),
                                             (118, 100, 1.75, 0.0, 0x80))
check("same integer speed, I slower and behind: separating, no exchange",
      (vxi, vxj) == (1.25, 1.75), (vxi, vxj))
(xi, yi, vxi, vyi), (xj, yj, vxj, vyj) = hit((100, 100, 1.75, 0.0, 0x80),
                                             (118, 100, 1.25, 0.0, 0x00))
check("same integer speed, I faster and behind: closing, exchanged",
      (vxi, vxj) == (1.25, 1.75), (vxi, vxj))

# --- the whole step, from the start lattice ---
run(S["sprmLaunch"], until=S["sprmLoop"])   # it falls into the main loop
run_len, worst, pairs_streak, outside = 3000, 0, {}, 0
for frame in range(run_len):
    run(S["sprmTick"])
    balls = [get(i) for i in range(N)]
    for i in range(N):
        x, y = balls[i][0], balls[i][1]
        if not (D["SPRM_BXMIN"] - BW <= x <= D["SPRM_BXMAX"] + BW
                and D["SPRM_BYMIN"] - BH <= y <= D["SPRM_BYMAX"] + BH):
            outside += 1
    for i in range(N):
        for j in range(i + 1, N):
            over = abs(balls[i][0] - balls[j][0]) < BW and abs(balls[i][1] - balls[j][1]) < BH
            k = (i, j)
            pairs_streak[k] = pairs_streak.get(k, 0) + 1 if over else 0
            worst = max(worst, pairs_streak[k])
check("%d frames: no pair stays overlapped more than 2 frames in a row" % run_len,
      worst <= 2, "longest overlap %d frames" % worst)
check("%d frames: every ball stays in the play area (within a ball of its walls)" % run_len,
      outside == 0, outside)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
