"""py65 test of native C float arithmetic and %f formatting in cfp.

cfp is built with the task-local float-printf option and native float; the task
is run with the real fp.lib loaded and kFpCall redirected to its fpExec, so the
compiler runtime helpers' fac1/fac2 handoff (including the fac_sc sign-compare
byte the library's binary handlers expect) and the gosf_ftoa %f formatter are
exercised for both signs.
"""
import os
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask                     # noqa: E402
from py65prolog import jumptable            # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


t = CTask(ROOT, "cfp", page=0x60, is_com=True)
jt = jumptable(ROOT)

blob = open(os.path.join(ROOT, "tasks-out", "fp.bin"), "rb").read()
origin = struct.unpack_from("<H", blob, 3)[0]
code_size = struct.unpack_from("<H", blob, 5)[0]
nlen = blob[12]
nfix = struct.unpack_from("<H", blob, 13 + nlen)[0]
fixoff = struct.unpack_from("<H", blob, 15 + nlen)[0]
base = 0x9000
delta = (0x90 - ((origin >> 8) + 1)) & 0xFF
body = bytearray(blob[256:256 + code_size])
for i in range(nfix):
    off = struct.unpack_from("<H", blob, fixoff + 2 * i)[0]
    body[off] = (body[off] + delta) & 0xFF
for i, byte in enumerate(body):
    t.mem[base + i] = byte
fp_exec = t.mem[base] | (t.mem[base + 1] << 8)
t.traps[jt["kFpCall"]] = lambda: setattr(t.mpu, "pc", fp_exec)

expected = [
    "cfp: fp.lib from C",
    "2+3=5.00",
    "2*3=6.00",
    "3/2=1.50",
    "2-3=-1.00",
    "pi=3.14159",
    "-pi=-3.14159",
    "-pi trunc=-3",
    "cmp(3,2) > 0",
    "cfp: done",
]
got = t.run().strip().splitlines()
check("cfp prints every arithmetic result and both signs", got == expected,
      "\n".join(got))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
