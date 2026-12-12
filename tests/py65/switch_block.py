"""Item 2 checks under py65, on the built kernel:
 1. kArgDma saves ($90) and restores ($91) the 16-byte switch block ($4000-$400F) for
    every slot at REU_KARG_BASE + slot*16, and touches no other REU byte.
 2. clearKArgShadow zeroes exactly that slot's 16 bytes.
 3. switchTask between two tasks carries kReadString's state: the outgoing task's
    block lands in its shadow, the incoming task's comes back into $4008-$400F."""
import importlib.util
import os
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")))
spec = importlib.util.spec_from_file_location("mc", ROOT / "tools" / "measure-cycles.py")
mc = importlib.util.module_from_spec(spec)
sys.argv = [sys.argv[0]]
spec.loader.exec_module(mc)

prg = (ROOT / "build" / "gordon-os.prg").read_bytes()
sym = mc.load_symbols(ROOT / "build" / "main.sym")
BASE, LEN, STRIDE = 0x9700, 16, 16
assert sym["readStrBuf"] == 0x4008 and sym["readStrMode"] == 0x400F, "layout"
fails = []
SLOTS = mc.slots(sym)


def blank():
    return bytearray(16 * 1024 * 1024)


# 1. kArgDma, every slot, both directions
for slot in range(SLOTS):
    m = mc.Machine(prg, blank(), sym)
    pat = bytes((slot * 31 + i * 7 + 1) & 0xFF for i in range(LEN))
    m.poke(0x4000, *pat)
    m.run(m.S("kArgDma"), a=0x90, x=slot)
    at = BASE + slot * STRIDE
    if bytes(m.reu[at:at + LEN]) != pat:
        fails.append("save slot %d" % slot)
    stray = [a for a in range(BASE - 16, BASE + SLOTS * STRIDE + 16)
             if m.reu[a] and not (at <= a < at + LEN)]
    if stray:
        fails.append("save slot %d wrote outside its shadow at %s" % (slot, [hex(a) for a in stray[:4]]))
    if m.mpu.x != slot:
        fails.append("save slot %d clobbered X" % slot)
    m2 = mc.Machine(prg, blank(), sym)
    pat2 = bytes((slot * 17 + i * 11 + 3) & 0xFF for i in range(LEN))
    m2.reu[at:at + LEN] = pat2
    after_block = m2.mem[0x4010]                 # crashSlot: must not be touched
    m2.run(m2.S("kArgDma"), a=0x91, x=slot)
    if bytes(m2.mem[0x4000 + i] for i in range(LEN)) != pat2:
        fails.append("restore slot %d" % slot)
    if m2.mem[0x4010] != after_block or m2.mem[0x4020 + slot] != 0:
        fails.append("restore slot %d wrote past the block" % slot)

# 2. clearKArgShadow, every slot
for slot in range(SLOTS):
    m = mc.Machine(prg, blank(), sym)
    for a in range(BASE, BASE + SLOTS * STRIDE):
        m.reu[a] = 0xA5
    m.run(m.S("clearKArgShadow"), x=slot)
    at = BASE + slot * STRIDE
    if any(m.reu[at:at + LEN]):
        fails.append("clear slot %d left bytes" % slot)
    others = [a for a in range(BASE, BASE + SLOTS * STRIDE)
              if not (at <= a < at + LEN) and m.reu[a] != 0xA5]
    if others:
        fails.append("clear slot %d touched %s" % (slot, [hex(a) for a in others[:4]]))

# 3. a real switch, task 1 -> task 2, carries kReadString's state
m = mc.Machine(prg, blank(), sym)
mc.task_state(m, alive=2)
task1 = bytes([0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x40, 0x5A, 0x07, 0x4F, 0x03, 0x12, 0x01, 0x80])
task2 = bytes([0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7, 0xA8, 0x80, 0x6B, 0x15, 0x4F, 0x09, 0x05, 0x00, 0x80])
m.poke(0x4000, *task1)
m.reu[BASE + 2 * STRIDE: BASE + 2 * STRIDE + LEN] = task2
m.mpu.sp = 0xFF
for b in (0x12, 0x34, 0x20, 0, 0, 0):
    m.push(b)
ret = m.S("irqResume") - 1
m.push(ret >> 8)
m.push(ret & 0xFF)
m.run(m.S("switchTask"), sp=m.mpu.sp, until=m.S("irqResume"))
if m.mem[0xFD] != 2:
    fails.append("switch went to task %d, not 2" % m.mem[0xFD])
if bytes(m.reu[BASE + STRIDE: BASE + STRIDE + LEN]) != task1:
    fails.append("switch did not save task 1's block (readStr bytes %s)"
                 % bytes(m.reu[BASE + STRIDE + 8: BASE + STRIDE + LEN]).hex())
live = bytes(m.mem[0x4000 + i] for i in range(LEN))
if live[8:] != task2[8:]:
    fails.append("switch did not restore task 2's readStr state (got %s)" % live[8:].hex())

print("switch block: kArgDma %d slots x 2 directions, clearKArgShadow %d slots, "
      "one task-to-task switch: %s"
      % (SLOTS, SLOTS, "all correct" if not fails else "%d FAILURE(S)" % len(fails)))
for f in fails:
    print("  " + f)
sys.exit(1 if fails else 0)
