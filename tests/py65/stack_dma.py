"""Run stackDma's save half (Y=$90) for every slot and several stack depths, and its
restore half (Y=$91), under py65; check the bytes go to/come from REU $00:(slot)(SP+1..FF)."""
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
bad = 0
checks = 0
SLOTS = mc.slots(sym)
for slot in range(SLOTS):
    for sp in (0x00, 0x7F, 0xE0, 0xF6):
        # save half: stack page $0100+sp+1..$01FF -> REU slot*256 + sp+1..
        m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
        for a in range(0x100):
            m.mem[0x100 + a] = (a * 7 + slot) & 0xFF
        m.poke(0xFD, slot)                       # curTask
        m.poke(0xFE, sp)                         # saveSP
        m.run(m.S("stackDma"), y=0x90, sp=0x40)  # our own frame low in the page
        lo = sp                                  # stackDma moves $0100+saveSP..$01FF
        want = bytes(m.mem[0x100 + a] for a in range(lo, 0x100))
        got = bytes(m.reu[slot * 256 + lo: slot * 256 + 0x100])
        checks += 1
        if got != want:
            bad += 1
            print("save BAD slot %d sp $%02X" % (slot, sp))
        # restore half: REU image -> stack page, then SP adopted
        m2 = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
        for a in range(0x100):
            m2.reu[slot * 256 + a] = (a * 13 + slot + 1) & 0xFF
        m2.poke(0xFD, slot)
        m2.poke(0xFE, sp)
        # stackDma's restore rts pops from the RESTORED stack: plant a return there
        ret = mc.SENTINEL - 1
        m2.reu[slot * 256 + ((sp + 1) & 0xFF)] = ret & 0xFF
        m2.reu[slot * 256 + ((sp + 2) & 0xFF)] = ret >> 8
        m2.run(m2.S("stackDma"), y=0x91, sp=0x40, until=mc.SENTINEL)
        want = bytes(m2.reu[slot * 256 + a] for a in range(lo, 0x100))
        got = bytes(m2.mem[0x100 + a] for a in range(lo, 0x100))
        checks += 1
        if got != want:
            bad += 1
            print("restore BAD slot %d sp $%02X" % (slot, sp))
print("stackDma: %d of %d save/restore checks correct (%d slots x 4 depths x 2)"
      % (checks - bad, checks, SLOTS))
sys.exit(1 if bad else 0)
