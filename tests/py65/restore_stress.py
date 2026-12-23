"""py65: repeated dlEvict/dlRestore cycles on the real kernel using ctsk.tsk.

Evicts a swapped ctsk task, restores it from the REU image, checks code pages,
instance-buffer zeroing, library refcounts and task/dyn state, then evicts it
again for several cycles. Also checks a missing restore file leaves the task
swapped without leaking pages.

Usage: python tests/py65/restore_stress.py [root]
"""
import importlib.util
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from py65prolog import to_screen  # noqa: E402

spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read()
b = open(os.path.join(ROOT, "tasks-out", "ctsk.bin"), "rb").read()
HDR = b[:256]
CODE = struct.unpack_from("<H", HDR, 5)[0]
DATA = HDR[7]
FLAGS = HDR[2]
MASK = struct.unpack_from("<H", HDR, 10)[0]
LIBS = 1 if (MASK & 0x4000) else 0           # LIB_STDIO
TA_ALIVE, TA_SWAPPED = 1, 4
DYN_SWAPPED = 0x80
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def used(m, S):
    return [p for p in range(115)
            if m.mem[S["poolBitmap"] + (p >> 3)] & (1 << (p & 7))]


def machine():
    m = mc.Machine(prg, bytearray(reu), sym)
    S = m.sym
    m.run(S["reuFsInitBoot"])
    mc.task_state(m, alive=2)
    for i in range(15):
        m.poke(S["poolBitmap"] + i, 0)
        m.poke(S["libStartPage"] + i, 0xFF)
        m.poke(S["libPages"] + i, 0)
        m.poke(S["libRefCount"] + i, 0)
    for slot in range(8):
        m.poke(S["dynTaskId"] + slot, 0xFF)
        m.poke(S["dynTaskFlags"] + slot, 0)
        m.poke(S["dynTaskResidency"] + slot, 0xFF)
    # ctsk in task slot 2, dyn slot 0, name pointer set below
    name = 0x6000
    for i, c in enumerate(list(to_screen("ctsk")) + [0]):
        m.mem[name + i] = c
    m.poke(S["dynTaskNameLo"], name & 0xFF)
    m.poke(S["dynTaskNameHi"], name >> 8)
    m.poke(S["dynTaskId"], 2)
    m.poke(S["dynTaskFlags"], FLAGS | DYN_SWAPPED)
    m.poke(S["dynTaskResidency"], 0xFF)
    m.poke(S["dynTaskLibMaskLo"], MASK & 0xFF)
    m.poke(S["dynTaskLibMaskHi"], (MASK >> 8) & 0xFF)
    m.poke(S["dynTaskSizeLo"], CODE & 0xFF)
    m.poke(S["dynTaskSizeHi"], CODE >> 8)
    m.poke(S["dynTaskStartPage"], 0)
    m.poke(S["dynTaskPageCount"], 0)
    m.poke(S["taskState"] + 2, TA_SWAPPED)
    m.poke(S["taskDataSize"] + 2, DATA)
    m.poke(S["taskDataPtrLo"] + 2, 0x00)
    m.poke(S["taskDataPtrHi"] + 2, 0x70)
    return m, S


pages = -(-CODE // 256)
check("fixture is ctsk with stdio declared and %d code pages" % pages,
      CODE > 0 and DATA > 0 and LIBS == 1 and pages == 4,
      "code=%d data=%d mask=%04X" % (CODE, DATA, MASK))

m, S = machine()
for cycle in range(3):
    # make the instance buffer dirty; restore must zero it
    for i in range(DATA):
        m.mem[0x7000 + i] = 0xAA
    m.run(S["dlRestore"], cap=300000)
    check("cycle %d restore: C=0, task ALIVE, code %d pages, stdio ref 1, buffer zeroed"
          % (cycle, pages),
          (m.mpu.p & 1) == 0 and m.mem[S["taskState"] + 2] == TA_ALIVE and
          (m.mem[S["dynTaskFlags"]] & DYN_SWAPPED) == 0 and
          m.mem[S["dynTaskPageCount"]] == pages and
          m.mem[S["dynTaskStartPage"]] == 0 and
          len(used(m, S)) == pages and
          m.mem[S["libRefCount"] + 14] == 1 and
          all(m.mem[0x7000 + i] == 0 for i in range(DATA)),
          "C=%d state=%d flags=%02X pages=%d used=%d ref=%d"
          % (m.mpu.p & 1, m.mem[S["taskState"] + 2], m.mem[S["dynTaskFlags"]],
             m.mem[S["dynTaskPageCount"]], len(used(m, S)),
             m.mem[S["libRefCount"] + 14]))
    m.run(S["dlEvict"], cap=300000)
    check("cycle %d evict: C=0, SWAPPED, pages back, stdio ref 0" % cycle,
          (m.mpu.p & 1) == 0 and m.mem[S["taskState"] + 2] == TA_SWAPPED and
          (m.mem[S["dynTaskFlags"]] & DYN_SWAPPED) != 0 and
          m.mem[S["libRefCount"] + 14] == 0 and used(m, S) == [],
          "C=%d state=%d flags=%02X used=%r ref=%d"
          % (m.mpu.p & 1, m.mem[S["taskState"] + 2], m.mem[S["dynTaskFlags"]],
             used(m, S), m.mem[S["libRefCount"] + 14]))

# --- missing restore file leaves the swapped task alone ----------------------
m, S = machine()
name = S["dynTaskNameHi"]                    # overwrite the name with a missing one
m.poke(0x6000, *list(to_screen("nosuch")) + [0])
m.run(S["dlRestore"], cap=300000)
check("missing restore file: task stays SWAPPED, no pages allocated, refcount unchanged",
      m.mem[S["taskState"] + 2] == TA_SWAPPED and
      (m.mem[S["dynTaskFlags"]] & DYN_SWAPPED) != 0 and
      used(m, S) == [] and m.mem[S["libRefCount"] + 14] == 0 and
      m.mem[S["libStartPage"] + 14] == 0xFF)

# --- eager-library restore: csprdm1 loads sprite.lib on restore, frees it on evict ---
def eager_machine():
    name = "csprdm1"
    b = open(os.path.join(ROOT, "tasks-out", name + ".bin"), "rb").read()
    hdr = b[:256]
    code = struct.unpack_from("<H", hdr, 5)[0]
    data = hdr[7]
    flags = hdr[2]
    mask = struct.unpack_from("<H", hdr, 10)[0]
    m = mc.Machine(prg, bytearray(reu), sym)
    S = m.sym
    m.run(S["reuFsInitBoot"])
    mc.task_state(m, alive=2)
    for i in range(15):
        m.poke(S["poolBitmap"] + i, 0)
        m.poke(S["libStartPage"] + i, 0xFF)
        m.poke(S["libPages"] + i, 0)
        m.poke(S["libRefCount"] + i, 0)
    for slot in range(8):
        m.poke(S["dynTaskId"] + slot, 0xFF)
        m.poke(S["dynTaskFlags"] + slot, 0)
        m.poke(S["dynTaskResidency"] + slot, 0xFF)
    name_addr = 0x6000
    for i, c in enumerate(list(to_screen(name)) + [0]):
        m.mem[name_addr + i] = c
    m.poke(S["dynTaskNameLo"], name_addr & 0xFF)
    m.poke(S["dynTaskNameHi"], name_addr >> 8)
    m.poke(S["dynTaskId"], 2)
    m.poke(S["dynTaskFlags"], flags | DYN_SWAPPED)
    m.poke(S["dynTaskResidency"], 0xFF)
    m.poke(S["dynTaskLibMaskLo"], mask & 0xFF)
    m.poke(S["dynTaskLibMaskHi"], (mask >> 8) & 0xFF)
    m.poke(S["dynTaskSizeLo"], code & 0xFF)
    m.poke(S["dynTaskSizeHi"], code >> 8)
    m.poke(S["dynTaskStartPage"], 0)
    m.poke(S["dynTaskPageCount"], 0)
    m.poke(S["taskState"] + 2, TA_SWAPPED)
    m.poke(S["taskDataSize"] + 2, data)
    m.poke(S["taskDataPtrLo"] + 2, 0x00)
    m.poke(S["taskDataPtrHi"] + 2, 0x70)
    for i in range(data):
        m.mem[0x7000 + i] = 0xAA
    return m, S, code, data


m, S, code2, data2 = eager_machine()
pages2 = -(-code2 // 256)
for cycle in range(2):
    for i in range(data2):
        m.mem[0x7000 + i] = 0xAA
    m.run(S["dlRestore"], cap=500000)
    check("csprdm1 cycle %d restore: code + eager sprite.lib loaded, stdio ref 1, buffer zeroed"
          % cycle,
          (m.mpu.p & 1) == 0 and m.mem[S["taskState"] + 2] == TA_ALIVE and
          m.mem[S["dynTaskPageCount"]] == pages2 and
          m.mem[S["libRefCount"] + 7] == 1 and
          m.mem[S["libStartPage"] + 7] != 0xFF and
          m.mem[S["libRefCount"] + 14] == 1 and
          len(used(m, S)) == pages2 + m.mem[S["libPages"] + 7] and
          all(m.mem[0x7000 + i] == 0 for i in range(data2)),
          "C=%d state=%d pages=%d sprite=%02X/%d ref7=%d ref14=%d used=%d"
          % (m.mpu.p & 1, m.mem[S["taskState"] + 2], m.mem[S["dynTaskPageCount"]],
             m.mem[S["libStartPage"] + 7], m.mem[S["libPages"] + 7],
             m.mem[S["libRefCount"] + 7], m.mem[S["libRefCount"] + 14],
             len(used(m, S))))
    m.run(S["dlEvict"], cap=500000)
    check("csprdm1 cycle %d evict: pages and eager sprite.lib freed" % cycle,
          (m.mpu.p & 1) == 0 and m.mem[S["taskState"] + 2] == TA_SWAPPED and
          m.mem[S["libRefCount"] + 7] == 0 and m.mem[S["libStartPage"] + 7] == 0xFF and
          m.mem[S["libRefCount"] + 14] == 0 and used(m, S) == [],
          "C=%d state=%d ref7=%d start7=%02X used=%d"
          % (m.mpu.p & 1, m.mem[S["taskState"] + 2], m.mem[S["libRefCount"] + 7],
             m.mem[S["libStartPage"] + 7], len(used(m, S))))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
