"""py65: EhBASIC fillBlock's per-bank DMA splitting on a REU larger than 512 KB.

EhBASIC's fillBlock zeroes BASIC memory through raw kReuFillReu, so it must
split at 64 KB REU bank ends itself and give the next bank's address whole.
The trap records every kReuFillReu request (address hi/lo, bank, length);
the code is placed at its nominal origin+$100 body address with the record
pointing at a chosen 24-bit FS offset.

Usage: python tests/py65/basic_fill_block.py [root]
"""
import os
import re
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import gordon_facts as gf  # noqa: E402
from py65.devices.mpu6502 import MPU  # noqa: E402
from py65.memory import ObservableMemory  # noqa: E402

BIN = os.path.join(ROOT, "tasks-out", "basic.bin")
SYM = os.path.join(ROOT, "tools", "assemble-tasks.sym")
SENTINEL = 0xFFF0
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def symbols():
    out = {}
    for line in open(SYM, encoding="utf-8", errors="replace"):
        m = re.match(r"\.label\s+(\w+)=\$([0-9a-fA-F]+)", line.strip())
        if m:
            out[m.group(1)] = int(m.group(2), 16)
    return out


def run_fill(base, ut1, length, fillbyte=0xAA):
    """Run basic's fillBlock and return (completed, transfers, final_ut1)."""
    sym = symbols()
    blob = open(BIN, "rb").read()
    origin = struct.unpack_from("<H", blob, 3)[0]
    code = struct.unpack_from("<H", blob, 5)[0]
    body = origin + 0x100
    # assemble-tasks.sym is the check variant shifted from the base origin;
    # normalize every label to the base binary's nominal body address.
    shift = sym["basicBinStart"] - origin
    fill_block = sym["fillBlock"] - shift

    mem = ObservableMemory()
    mpu = MPU(memory=mem)
    for i, byte in enumerate(blob[256:256 + code]):
        mem[body + i] = byte
    rec = 0x0A00
    mem[0xF1] = rec & 0xFF
    mem[0xF2] = rec >> 8
    mem[rec + 2] = base & 0xFF
    mem[rec + 3] = (base >> 8) & 0xFF
    mem[rec + 4] = (base >> 16) & 0xFF
    mem[0x71] = ut1 & 0xFF
    mem[0x72] = ut1 >> 8
    trap = gf.jumptable_addresses(root=ROOT)["kReuFillReu"]
    mem[trap] = 0x60                         # RTS: just record the request
    mpu.sp = 0xFD
    mem[0x1FE] = (SENTINEL - 1) & 0xFF
    mem[0x1FF] = (SENTINEL - 1) >> 8
    mpu.a = fillbyte
    mpu.x = length & 0xFF
    mpu.y = length >> 8
    mpu.pc = fill_block
    mpu.p = 0x24
    transfers = []
    steps = 0
    while steps < 50000:
        if mpu.pc == trap:
            transfers.append((mem[0x4000] | mem[0x4001] << 8,
                              mem[0x4002],
                              mem[0x4003] | mem[0x4004] << 8, mpu.a))
        if mpu.pc == SENTINEL:
            break
        mpu.step()
        steps += 1
    return mpu.pc == SENTINEL, transfers, mem[0x71] | mem[0x72] << 8


# absolute REU address = FS offset base + ut1 + $05D000 (data base bank 5 $D000)
def abs_addr(base, ut1):
    return base + ut1 + 0x05D000


def expect_cases(cases):
    for label, base, ut1, length, want in cases:
        ok, got, end_ut1 = run_fill(base, ut1, length)
        check("%s: fillBlock splits at bank boundaries and completes" % label,
              ok and got == want and end_ut1 == (ut1 + length) & 0xFFFF and
              all(t[3] == 0xAA for t in got),
              "complete=%s end_ut1=$%04X got=%r" % (ok, end_ut1, got))


expect_cases([
    ("at bank start (FS offset $3000 = bank 6 $0000)",
     0x3000, 0, 1, [(0, 6, 1, 0xAA)]),
    ("crossing 64 KB bank end ($FF00 -> bank 6 $0000)",
     0x2F00, 0, 0x200, [(0xFF00, 5, 0x100, 0xAA), (0, 6, 0x100, 0xAA)]),
    ("crossing the >512 KB step (bank 7 $FF00 -> bank 8 $0000)",
     0x22F00, 0, 0x180, [(0xFF00, 7, 0x100, 0xAA), (0, 8, 0x80, 0xAA)]),
    ("starting mid-bank and crossing ($FF80 -> bank 6 $0000)",
     0x2F80, 0, 0x180, [(0xFF80, 5, 0x80, 0xAA), (0, 6, 0x100, 0xAA)]),
    ("several chunks within one bank",
     0x1000, 0x100, 0x300,
     [(0xE100, 5, 0x100, 0xAA), (0xE200, 5, 0x100, 0xAA), (0xE300, 5, 0x100, 0xAA)]),
])
# ensure the fixture offset arithmetic agrees with the comment above
check("REU absolute address helper matches data base bank 5 $D000",
      abs_addr(0x2F00, 0) == 0x5FF00 and abs_addr(0x22F00, 0) == 0x7FF00)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
