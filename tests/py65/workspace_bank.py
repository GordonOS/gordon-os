"""py65: clearSlotWorkspace clears the slot's 4 KB workspace in REU banks 248-249 and
nothing else.

The workspace's address is REU_WS_BASE + slot x REU_WS_SIZE, a 24-bit address whose
bank byte must come from REU_WS_BANK: KickAssembler's '>' takes bits 8-15, which are
0 for $F80000, so a site using it aims the transfer at bank 0 -- where the kernel
keeps the task stack images, the ZP and kArg shadows, the bounce buffer, the thread
names and the sprite blocks. Slots 0, 1, 15, 16 and the last one cover both
sides of the bank carry (slot 16 is the first in bank 249).

Usage: python tests/py65/workspace_bank.py [root]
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

WS_BASE, WS_SIZE, MARK = 0xF80000, 0x1000, 0xA5
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


SLOTS = mc.slots(sym)
for slot in (0, 1, 15, 16, SLOTS - 1):
    reu = bytearray(16 * 1024 * 1024)
    for a in range(0x000000, 0x010000):               # bank 0: the kernel's own REU data
        reu[a] = MARK
    for a in range(WS_BASE, WS_BASE + SLOTS * WS_SIZE):  # every slot's workspace
        reu[a] = MARK
    m = mc.Machine(prg, reu, sym)
    m.run(sym["clearSlotWorkspace"], x=slot, until=None)
    reu = m.reu                                       # the machine transfers into its own copy
    lo = WS_BASE + slot * WS_SIZE
    mine = reu[lo:lo + WS_SIZE]
    check("slot %2d: its workspace ($%06X-$%06X) is all zeros" % (slot, lo, lo + WS_SIZE - 1),
          mine == bytes(WS_SIZE), "%d bytes not cleared" % sum(1 for b in mine if b))
    others = reu[WS_BASE:lo] + reu[lo + WS_SIZE:WS_BASE + SLOTS * WS_SIZE]
    check("slot %2d: every other slot's workspace is untouched" % slot,
          all(b == MARK for b in others), "%d bytes changed" % sum(1 for b in others if b != MARK))
    bank0 = reu[0x000000:0x010000]
    check("slot %2d: REU bank 0 is untouched" % slot,
          all(b == MARK for b in bank0), "%d bytes changed" % sum(1 for b in bank0 if b != MARK))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
