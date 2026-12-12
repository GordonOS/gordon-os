"""reuDma8 under py65: the 8-byte glyph read at every bank edge, on the hardest REU.

The REU modelled here is the worst case reuDma8 has to survive:
  * $DF06 reads back as bank | $F8 (a REU larger than 512 KB: the upper bits of the
    bank latch cannot be read), so a routine that read the bank back would fail;
  * the REU address wraps inside its bank ($xxFFFF -> $xx0000), so a single 8-byte
    transfer across a bank top would fetch the wrong bytes.
Every start from $FFF0 to $FFFF is read in banks 0-8 (7 -> 8 is the 512 KB line),
plus starts away from the top, into a destination that crosses a page. Each read must
deliver the 8 bytes of the LINEAR REU address bank:addr .. +7 and write nothing else.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from py65kernel import Machine, load_symbols  # noqa: E402

fails = 0


def check(tag, ok, detail=""):
    global fails
    print("%s  %s %s" % ("ok  " if ok else "FAIL", tag, detail))
    fails += 0 if ok else 1


class WorstReu(Machine):
    def _reu_read(self, addr):
        if addr - 0xDF00 == 6:
            return self.regs[6] | 0xF8
        return Machine._reu_read(self, addr)

    def _transfer(self, cmd):
        g = self.regs
        c64 = g[2] | g[3] << 8
        bank, off = g[6], g[4] | g[5] << 8
        count = (g[7] | g[8] << 8) or 0x10000
        assert cmd & 3 == 1, "reuDma8 only reads"
        for _ in range(count):
            self.mem[c64] = self.reu[(bank << 16) | off]
            c64 = (c64 + 1) & 0xFFFF
            off = (off + 1) & 0xFFFF          # wraps inside the bank
        self.dmas += 1
        self.status |= 0x40
        g[2], g[3] = c64 & 0xFF, c64 >> 8
        g[4], g[5] = off & 0xFF, off >> 8
        g[7], g[8] = 1, 0


sym = load_symbols(str(ROOT / "build" / "main.sym"))
prg = (ROOT / "build" / "gordon-os.prg").read_bytes()
reu = bytearray(16 * 65536)
for i in range(len(reu)):
    reu[i] = (i * 7 + (i >> 8) * 13 + (i >> 16) * 101) & 0xFF
m = WorstReu(prg, reu, sym)
DMA8 = m.S("reuDma8")
DEST = 0x60FC                                  # the 8 bytes cross a page

cases = [(bank, 0xFFF0 + k) for bank in range(9) for k in range(16)]
cases += [(5, 0xD000), (5, 0x1234), (7, 0x00F8), (7, 0xFEFF)]
bad = []
for bank, addr in cases:
    for i in range(DEST - 4, DEST + 12):
        m.mem[i] = 0xEE
    m.regs[2], m.regs[3] = DEST & 0xFF, DEST >> 8
    m.regs[4], m.regs[5], m.regs[6] = addr & 0xFF, addr >> 8, bank
    m.run(DMA8, a=bank)
    lin = (bank << 16) | addr
    want = bytes(reu[lin:lin + 8])
    got = bytes(m.mem[DEST + i] for i in range(8))
    around = [m.mem[i] for i in range(DEST - 4, DEST)] + [m.mem[i] for i in range(DEST + 8, DEST + 12)]
    split = addr >= 0xFFF9
    if got != want or any(b != 0xEE for b in around) or m.dmas != (2 if split else 1):
        bad.append("bank %d $%04X: %s want %s, dmas %d" % (bank, addr, got.hex(), want.hex(), m.dmas))
check("reuDma8: %d reads (every start $FFF0-$FFFF in banks 0-8, and four away from the top) "
      "deliver their 8 linear bytes, write nothing else, and split only from $FFF9" % len(cases),
      not bad, "; ".join(bad[:4]))
print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
