"""py65: loader/library interrupt-flag edges on the built kernel.

libLoad wraps its work in php/sei/plp and must return with the caller's I flag
unchanged on both success and failure; libHold has the same contract. These
matter because tasks routinely call library entries with interrupts enabled and
must not be left masked after a load (or unmasked when they held SEI).

Usage: python tests/py65/interrupt_edges.py [root]
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from reufs import DIR_BASE, ReuImage  # noqa: E402

spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read()
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def call(m, addr, a=0, x=0, p=0x24, cap=300000):
    m.mpu.sp = 0xFF
    m.push((mc.SENTINEL - 1) >> 8)
    m.push((mc.SENTINEL - 1) & 0xFF)
    m.mpu.a, m.mpu.x, m.mpu.y = a, x, 0
    m.mpu.pc, m.mpu.p = addr, p
    for _ in range(cap):
        if m.mpu.pc == mc.SENTINEL:
            return m.mpu.p
        m.mpu.step()
    raise SystemExit("interrupt_edges: $%04X did not return" % addr)


def machine(img=None):
    m = mc.Machine(prg, bytearray(reu if img is None else img), sym)
    m.run(sym["reuFsInitBoot"])
    return m


for want_i in (False, True):
    p_in = 0x20 | (0x04 if want_i else 0)
    for label, img, prepared, expect_carry in (
            ("success", None, None, False),
            ("missing library", None, "tombstone", True),
            ("corrupt library", None, "corrupt", True)):
        m = machine()
        if prepared == "tombstone":
            slot = ReuImage(os.path.join(ROOT, "reu", "REU.bin")).find("/gordonos/time.lib").slot
            m.reu[DIR_BASE + slot * 32] |= 0x80
        elif prepared == "corrupt":
            e = ReuImage(os.path.join(ROOT, "reu", "REU.bin")).find("/gordonos/time.lib")
            m.reu[0x05D000 + e.offset] ^= 0xFF
        p_out = call(m, sym["libLoad"], a=0, p=p_in)
        check("libLoad %s keeps caller I=%d (C=%d)"
              % (label, int(want_i), int(expect_carry)),
              bool(p_out & 4) == want_i and bool(p_out & 1) == expect_carry,
              "p in=$%02X out=$%02X" % (p_in, p_out))

# libHold wraps its mask update/release in php/sei/plp as well.
for want_i in (False, True):
    m = machine()
    S = m.sym
    m.poke(S["curTask"], 1)
    for slot in range(8):
        m.poke(S["dynTaskId"] + slot, 0xFF)
    m.poke(S["dynTaskId"], 1)
    m.poke(S["dynTaskLibMaskLo"], 0)
    m.poke(S["dynTaskLibMaskHi"], 0)
    p_in = 0x20 | (0x04 if want_i else 0)
    p_out = call(m, S["libHold"], a=0, p=p_in)
    check("libHold keeps caller I=%d" % int(want_i),
          bool(p_out & 4) == want_i and (p_out & 1) == 0,
          "p in=$%02X out=$%02X" % (p_in, p_out))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
