"""py65 test of compact's data move (cmpMove, cmvBank) on the built kernel.

compact moves every live file down through a 128-byte bounce buffer, and cmvBank clamps
each chunk so no transfer crosses a 64 KB REU bank. The clamp matters most at a 512 KB
step: the REU's address counter does not carry out of bank 7, 15, 23, ..., so a chunk
that crossed one would put the rest of its bytes 512 KB lower
(docs/c64_1750_REU_programming_guide.md, section 9). This runs compact's own cmpMove
against the kernel's REU primitives and checks, for moves across 512 KB steps and plain
bank steps, with several shifts and lengths:

* no transfer crosses a bank (the clamp's guarantee, checked on every DMA);
* the moved bytes equal the source, on an REU model whose counter wraps within its
  512 KB like VICE's, so a crossing that got through would also show as wrong data.

Uses compact's "check" build (origin $5200) and tools/assemble-tasks.sym.
Usage: python tests/py65/compact_move.py [root]
"""
import os
import random
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
ksym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
TS = {}
for line in open(os.path.join(ROOT, "tools", "assemble-tasks.sym"), encoding="utf-8", errors="replace"):
    m = re.match(r"\s*\.label\s+(\w+)=\$([0-9a-fA-F]+)", line)
    if m:
        TS.setdefault(m.group(1), int(m.group(2), 16))
C = {m.group(1): int(m.group(2))
     for m in re.finditer(r"^\.const\s+(CMP_\w+)\s*=\s*(\d+)",
                          open(os.path.join(ROOT, "src", "tasks", "cmd", "compact.inc"), encoding="utf-8").read(), re.M)}
ORIGIN = 0x5200
image = open(os.path.join(ROOT, "tasks-out", "temp", "compact.check.bin"), "rb").read()
assert TS["compactBinStart"] == ORIGIN, "assemble-tasks.sym is not the check variant"

DATA_BASE = 0x05D000                  # FS offset 0 = REU bank 5 $D000
INST = 0x7000                         # compact's instance buffer (dataPtr)
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


class Vice512(pk.Machine):
    """The kernel machine, with an REU address counter that wraps inside its 512 KB block,
    and a record of every transfer's start and length."""
    def _transfer(self, cmd):
        g = self.regs
        start = g[4] | g[5] << 8 | g[6] << 16
        count = (g[7] | g[8] << 8) or 0x10000
        self.log.append((start, count))
        c64 = g[2] | g[3] << 8
        reu = start
        kind = cmd & 3
        for _ in range(count):
            if kind == 0:
                self.reu[reu] = self.mem[c64]
            elif kind == 1:
                self.mem[c64] = self.reu[reu]
            c64 = (c64 + 1) & 0xFFFF
            reu = (reu & ~0x7FFFF) | ((reu + 1) & 0x7FFFF)
        self.stall += count
        self.dmas += 1
        self.status |= 0x40


def put3(m, off, v):
    m.poke(INST + off, v & 0xFF, v >> 8 & 0xFF, v >> 16)


def move(src_abs, shift, length, seed):
    """cmpMove `length` bytes from absolute REU src_abs to src_abs - shift."""
    m = Vice512(prg, bytearray(16 * 1024 * 1024), ksym)
    m.log = []
    for i, b in enumerate(image):
        m.mem[ORIGIN + i] = b
    rnd = random.Random(seed)
    lo, hi = src_abs - shift - 0x400, src_abs + length + 0x400
    for a in range(lo, hi):
        m.reu[a] = rnd.randrange(256)
    want = bytes(m.reu[src_abs:src_abs + length])
    m.poke(ksym["dataPtr"], INST & 0xFF, INST >> 8)
    m.poke(INST + C["CMP_DBHI"], DATA_BASE >> 8 & 0xFF)
    m.poke(INST + C["CMP_DBBANK"], DATA_BASE >> 16)
    put3(m, C["CMP_MSRC"], src_abs - DATA_BASE)
    put3(m, C["CMP_MDST"], src_abs - shift - DATA_BASE)
    m.poke(INST + C["CMP_MLEN"], length & 0xFF, length >> 8)
    m.run(TS["cmpMove"], cap=20000000)
    dst = src_abs - shift
    got = bytes(m.reu[dst:dst + length])
    crossing = [(hex(s), n) for s, n in m.log if (s & 0xFFFF) + n > 0x10000]
    return got == want, crossing, len(m.log)


cases = []
for boundary in (0x080000, 0x100000, 0x400000):        # 512 KB steps: bank 7 -> 8, 15 -> 16, 63 -> 64
    for shift in (0x2FC, 0x01, 0x7F, 0x80, 0x81, 0x1234):
        cases.append(("512 KB step $%06X" % boundary, boundary - 0x180, shift, 0x400))
for boundary in (0x0A0000, 0x130000):                   # plain bank steps
    for shift in (0x2FC, 0x80):
        cases.append(("bank step $%06X" % boundary, boundary - 0x180, shift, 0x400))
cases.append(("a 60,192-byte file across $100000", 0x0F7660, 0x2FC, 60192))

for n, (label, src, shift, length) in enumerate(cases):
    ok, crossing, dmas = move(src, shift, length, n)
    check("%s, shift $%X, %d B from $%06X: no transfer crosses a bank, bytes right (%d DMAs)"
          % (label, shift, length, src, dmas), ok and not crossing,
          "data %s, crossing %s" % ("ok" if ok else "WRONG", crossing[:3]))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
