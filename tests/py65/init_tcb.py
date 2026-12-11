"""Run the built kernel's initTCB_ptr for every task slot under py65 and check the
8-byte spawn frame lands at REU $00:(slot)F8, with savedSP = $F7.
Uses tools/measure-cycles.py's Machine."""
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
reu = bytearray(16 * 1024 * 1024)
sym = mc.load_symbols(ROOT / "build" / "main.sym")
irq_ret = sym["irqRet"] - 1
SLOTS = mc.slots(sym)
bad = []
for slot in range(SLOTS):
    m = mc.Machine(prg, reu, sym)
    entry = 0x5700 + slot * 0x100
    m.poke(0xF7, entry & 0xFF, entry >> 8)          # spawnPtr = the task's entry
    for i in range(256):                            # the whole image page: zeros
        m.reu[slot * 256 + i] = 0
    cycles = m.run(m.S("initTCB_ptr"), x=slot)
    frame = bytes(m.reu[slot * 256 + 0xF8: slot * 256 + 0x100])
    want = bytes([irq_ret & 0xFF, irq_ret >> 8, 0, 0, 0, 0, entry & 0xFF, entry >> 8])
    others = [p for p in range(SLOTS) if p != slot and any(m.reu[p * 256 + 0xF8: p * 256 + 0x100])]
    saved = m.mem[m.S("savedSP") + slot]
    ok = frame == want and saved == 0xF7 and m.mpu.x == slot and not others
    if not ok:
        bad.append((slot, frame.hex(), want.hex(), hex(saved), m.mpu.x, others))
print("initTCB_ptr: %d of %d slots correct (%d cycles for the last)" % (SLOTS - len(bad), SLOTS, cycles))
for b in bad:
    print("  BAD slot %d frame %s want %s savedSP %s X %s stray writes %s" % b)
sys.exit(1 if bad else 0)
