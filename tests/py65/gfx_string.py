"""py65 test: gfx.lib's gxString leaves dataPtr pointing at the task's instance buffer.

The scheduler saves the live dataPtr ($F1/$F2) into the task's instance-buffer
record on every switch. A routine that returns with dataPtr moved into the image
corrupts that record, and a later spawn into the slot zeroes the record's bytes.

Calling kGfxString with an empty string runs the whole prologue/epilogue without
needing a surface, so the test only checks that dataPtr comes back unchanged and
that the routine really ran (its colour byte was written).
Usage: python tests/py65/gfx_string.py [root]
"""
import os
import sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

GFX_COLOR = 0xED44
DATA_PTR = 0xF1
K_PTR = 0xF5
K_ARG = 0x4000
ENTRY_STRING = 11
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


bin_path = os.path.join(ROOT, "tasks-out", "gfxlib.bin")
blob = open(bin_path, "rb").read()
check("gfxlib.bin has the task/lib magic", blob[:2] == b"GO", repr(blob[:2]))
nlen = blob[12]
fixcnt = blob[13 + nlen] | (blob[14 + nlen] << 8)
fixoff = blob[15 + nlen] | (blob[16 + nlen] << 8)
check("gfxlib.bin has a fixup table right after the code", fixcnt > 0 and fixoff + 2 + fixcnt * 2 == len(blob),
      "fixcnt=%d fixoff=%d len=%d" % (fixcnt, fixoff, len(blob)))

mem = ObservableMemory()
for i, b in enumerate(blob):
    mem[0x5000 + i] = b

entry = mem[0x5100 + 2 * ENTRY_STRING] | (mem[0x5101 + 2 * ENTRY_STRING] << 8)
check("the string entry points into the loaded image", 0x5100 <= entry < 0x5000 + len(blob),
      "$%04X" % entry)

mem[K_PTR] = 0x00
mem[K_PTR + 1] = 0x03                 # kPtr = $0300: the empty string
mem[0x0300] = 0x00
mem[DATA_PTR] = 0x34
mem[DATA_PTR + 1] = 0x12              # sentinel instance buffer $1234
mem[K_ARG] = 0
mem[K_ARG + 1] = 0
mem[K_ARG + 2] = 0
mem[0x0200], mem[0x0201], mem[0x0202], mem[0x0203] = 0x20, entry & 0xFF, entry >> 8, 0xEA

mpu = MPU(memory=mem)
mpu.pc, mpu.a, mpu.x, mpu.y, mpu.sp, mpu.p = 0x0200, 7, 0, 0x77, 0xFF, 0x20
steps = 0
while mpu.pc != 0x0203 and steps < 2000:
    mpu.step()
    steps += 1

check("kGfxString ran to its return", mpu.pc == 0x0203, "PC=$%04X steps=%d" % (mpu.pc, steps))
check("kGfxString stored the colour", mem[GFX_COLOR] == 7, "colour=%d" % mem[GFX_COLOR])
check("kGfxString preserved dataPtr", mem[DATA_PTR] == 0x34 and mem[DATA_PTR + 1] == 0x12,
      "dataPtr=$%02X%02X" % (mem[DATA_PTR + 1], mem[DATA_PTR]))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
