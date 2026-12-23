"""py65: kLibHold's mask update for low and high library bits.

kLibHold accepts an 8-bit keep mask in A: low libraries in the mask stay, and
the high-half libraries (ids 8-15) are always released because their bits
cannot be expressed in A. The stored per-dyn-slot mask must reflect that: the
low byte becomes the keep mask and the high byte becomes 0, so a later
dynLibRelease does not walk bits of libraries already released.

Usage: python tests/py65/libhold_masks.py [root]
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def case(label, lo, hi, keep, want_refs):
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.sym
    m.poke(S["curTask"], 1)
    for slot in range(8):
        m.poke(S["dynTaskId"] + slot, 0xFF)
    m.poke(S["dynTaskId"], 1)
    m.poke(S["dynTaskLibMaskLo"], lo)
    m.poke(S["dynTaskLibMaskHi"], hi)
    for i in range(15):
        m.poke(S["libRefCount"] + i, 1 if ((lo >> i) & 1 if i < 8 else (hi >> (i - 8)) & 1) else 0)
    m.run(S["libHold"], a=keep, sp=0xFF)
    got_lo = m.mem[S["dynTaskLibMaskLo"]]
    got_hi = m.mem[S["dynTaskLibMaskHi"]]
    refs = {i: m.mem[S["libRefCount"] + i] for i in want_refs}
    check("%s: stored mask = keep low / 0 high, kept refs intact, others released" % label,
          got_lo == keep and got_hi == 0 and refs == want_refs and m.mpu.sp == 0xFF,
          "mask=%02X/%02X keep=%02X refs=%r sp=%02X" % (got_lo, got_hi, keep, refs, m.mpu.sp))


# A keep bit in the low half preserves that library; other low bits and all
# high-half bits are released.
case("keep LIB_TIME", 0x01 | 0x04 | 0x20, 0x01 | 0x02, 0x01,
     {0: 1, 2: 0, 5: 0, 8: 0, 9: 0})
# keep = 0 releases every declared library, low and high.
case("keep nothing", 0x03, 0x03, 0x00,
     {0: 0, 1: 0, 8: 0, 9: 0})
# A high-half library cannot be kept via A; it is released and its bit cleared.
case("high half always released", 0x00, 0x01, 0xFF,
     {0: 0, 1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0, 8: 0})

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
