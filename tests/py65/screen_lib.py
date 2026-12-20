"""py65 test of screen.lib's five entries against the kernel tables they use.
Kernel routines it calls (doGfxSwitch, surfFreeSlot) are stubs that record calls.
Usage: python tests/py65/screen_lib.py [root]"""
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
code = open(ROOT + "/tasks-out/screenlib.bin", "rb").read()

SLOTS = K["totalTasks"] - K["taskState"]      # MAX_TASKS, off the table's own extent
TABLES = ["screenAlloc", "screenOwner", "taskGfxReuLo", "taskGfxReuHi", "taskGfxReuBank",
          "screenKind", "taskGfxBorder", "taskGfxBg0", "taskGfxBg1", "taskGfxBg2",
          "taskTextColor", "taskCursorColor", "taskScrollTop", "taskScrollBottom",
          "taskShadowFlag", "taskState"]
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    if not cond:
        fails += 1


def machine():
    mem = ObservableMemory()
    mpu = MPU(memory=mem)
    for i, b in enumerate(code):
        mem[0x5000 + i] = b
    calls = []
    for name in ("doGfxSwitch", "surfFreeSlot"):
        a = K[name]
        mem[a] = 0x60                                      # rts
        mem.subscribe_to_read([a], lambda addr, n=name: (calls.append((n, mpu.x, mem[0x4000])), 0x60)[1])
    for t in TABLES:
        for s in range(SLOTS):
            mem[K[t] + s] = 0
    return mpu, mem, calls


def entry(mem, i):
    return mem[0x5100 + 2 * i] | mem[0x5101 + 2 * i] << 8


def call(mpu, mem, i, a=0, x=0, y=0x77, p=0x20):
    e = entry(mem, i)
    mem[0x0200], mem[0x0201], mem[0x0202], mem[0x0203] = 0x20, e & 0xFF, e >> 8, 0xEA
    mpu.pc, mpu.a, mpu.x, mpu.y, mpu.sp, mpu.p = 0x0200, a, x, y, 0xFF, p
    n = 0
    while mpu.pc != 0x0203:
        mpu.step()
        n += 1
        assert n < 5000
    return mpu


def surface(mem, s, base):
    """Give slot s a recognisable surface: field t = base + table index."""
    for j, t in enumerate(TABLES[2:14]):
        mem[K[t] + s] = (base + j) & 0xFF


def fields(mem, s):
    return [mem[K[t] + s] for t in TABLES[2:14]]


# --- kShareScreen (0): curTask 5 shares 3's surface; 3 is on the display ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["kbFocus"]] = 3
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 0xFF
surface(mem, 3, 0x40)
mem[K["taskShadowFlag"] + 5] = 1
mem[0x07E8], mem[0x07E9] = 12, 7
r = call(mpu, mem, 0, x=3)
check("share: C=0, X kept", not (r.p & 1) and r.x == 3)
check("share: slot 5 has 3's surface fields", fields(mem, 5) == fields(mem, 3))
check("share: owner = 3, alloc = 1, shadow off", mem[K["screenOwner"] + 5] == 3 and mem[K["screenAlloc"] + 5] == 1 and mem[K["taskShadowFlag"] + 5] == 0)
check("share: cursor seeded from the displayed tail (12,7)", mem[K["cursorCol"]] == 12 and mem[K["cursorRow"]] == 7)
check("share: interrupts back on", not (r.p & 4))
check("share: nothing freed", calls == [])

# --- kShareScreen: 3 NOT displayed -> cursor untouched ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["kbFocus"]] = 1
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 0xFF
mem[K["cursorCol"]], mem[K["cursorRow"]] = 99, 98
r = call(mpu, mem, 0, x=3)
check("share, not displayed: cursor untouched", mem[K["cursorCol"]] == 99 and mem[K["cursorRow"]] == 98)

# --- kShareScreen: the sharer owned a surface -> it is freed first ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 0xFF
mem[K["screenAlloc"] + 5], mem[K["screenOwner"] + 5] = 1, 0xFF
r = call(mpu, mem, 0, x=3)
check("share, sharer owned one: surfFreeSlot(5) once", [c[:2] for c in calls] == [("surfFreeSlot", 5)])
check("share, sharer owned one: then shares 3", mem[K["screenOwner"] + 5] == 3 and r.x == 3)

# --- kShareScreen: target has no surface ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
r = call(mpu, mem, 0, x=3)
check("share, no surface: C=1, nothing written", (r.p & 1) and mem[K["screenOwner"] + 5] == 0)

# --- kTakeScreenOwnership (1): 5 takes dead 3's owned surface ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 0xFF
surface(mem, 3, 0x60)
want = fields(mem, 3)
r = call(mpu, mem, 1, x=3)
check("take: C=0", not (r.p & 1))
check("take: slot 5 owns 3's surface", fields(mem, 5) == want and mem[K["screenOwner"] + 5] == 0xFF and mem[K["screenAlloc"] + 5] == 1)
check("take: source cleared (alloc, owner, kind, slot)", [mem[K[t] + 3] for t in ("screenAlloc", "screenOwner", "screenKind", "taskGfxReuLo", "taskGfxReuHi", "taskGfxReuBank")] == [0] * 6)
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["taskState"] + 3] = 1
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 0xFF
r = call(mpu, mem, 1, x=3)
check("take: a live source is refused (C=1)", (r.p & 1) and mem[K["screenAlloc"] + 5] == 0)
mpu, mem, calls = machine()
mem[K["curTask"]] = 5
mem[K["screenAlloc"] + 3], mem[K["screenOwner"] + 3] = 1, 2
r = call(mpu, mem, 1, x=3)
check("take: a sharing source is refused (C=1)", (r.p & 1))

# --- kViewScreen (2) ---
mpu, mem, calls = machine()
mem[K["kbFocus"]] = 4
r = call(mpu, mem, 2, x=6)
check("view: doGfxSwitch with kArg = focus 4, X = 6", calls and calls[0] == ("doGfxSwitch", 6, 4))
check("view: X kept, C=0", r.x == 6 and not (r.p & 1))

# --- kGetScrollRegion (3) ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 7
mem[K["taskScrollTop"] + 7], mem[K["taskScrollBottom"] + 7] = 2, 20
r = call(mpu, mem, 3)
check("getScrollRegion: A = 2, X = 20, C=0, Y kept", r.a == 2 and r.x == 20 and not (r.p & 1) and r.y == 0x77)

# --- kSetCursorColor (4) ---
mpu, mem, calls = machine()
mem[K["curTask"]] = 7
call(mpu, mem, 4, a=13)
check("setCursorColor: taskCursorColor[7] = 13", mem[K["taskCursorColor"] + 7] == 13)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
