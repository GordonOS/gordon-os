"""py65 test of reuDetectSize (reu-fs.inc): the boot check that refuses an REU under 16 MB.

An REU of N banks ignores the bank bits above N-1, so the model here maps every
address onto bank (bank mod N) of the shipped image. Checked against the built kernel:

* on a 16 MB REU it falls into reuFsInitBoot: the FS comes up as it does without the
  check, the text matrix is untouched and the REU image is byte-identical afterwards;
* it does so whatever the two probed bytes hold, including bank 127's byte equal to
  bank 255's and equal to its complement (no false refusal);
* on every smaller size (1 to 128 banks) it halts at rdsHalt with "needs a 16mb reu"
  in the text matrix at $0400, before reuFsInitBoot runs, and the REU is unchanged.

Usage: python tests/py65/reu_size_check.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
image = bytes(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read())
MSG = "needs a 16mb reu"
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def sc(text):
    """screencode_mixed: lower case letters are 1-26, digits and space as ASCII."""
    return bytes(ord(c) - 0x60 if "a" <= c <= "z" else ord(c) for c in text)


class AliasedReu:
    """An REU of `banks` banks: bank b is physical bank b mod banks."""
    def __init__(self, data, banks):
        self.data = bytearray(data)
        self.mask = banks * 0x10000 - 1

    def __getitem__(self, i):
        return self.data[i & self.mask]

    def __setitem__(self, i, v):
        self.data[i & self.mask] = v


def boot(banks, data=image):
    m = pk.Machine(prg, b"", sym)
    m.reu = AliasedReu(data, banks)
    S = m.S
    m.poke(S("reuFsEnabled"), 0xEE)
    m.poke(S("reuDirPage"), 0xEE)
    for i in range(40):
        m.poke(0x0400 + i, 0xEE)
    return m


# --- 16 MB: passes, FS up, nothing changed -----------------------------------------
m = boot(256)
m.run(m.S("reuDetectSize"))
check("16 MB: FS enabled ($A5), as reuFsInitBoot leaves it", m.mem[m.S("reuFsEnabled")] == 0xA5,
      "$%02X" % m.mem[m.S("reuFsEnabled")])
check("16 MB: page 0 read (reuDirPage = 0)", m.mem[m.S("reuDirPage")] == 0, m.mem[m.S("reuDirPage")])
check("16 MB: text matrix untouched", all(m.mem[0x0400 + i] == 0xEE for i in range(40)))
check("16 MB: REU image byte-identical", m.reu.data == image,
      [hex(i) for i in range(len(image)) if m.reu.data[i] != image[i]][:4])
check("16 MB: five probe transfers, then the page read", m.dmas == 6, m.dmas)

B127, B255 = 0x7FFFF0, 0xFFFFF0
for v127, v255 in ((0x00, 0xFF), (0x5A, 0x5A), (0xA5, 0x5A), (0xFF, 0x00), (0x33, 0xCC)):
    data = bytearray(image)
    data[B127], data[B255] = v127, v255
    m = boot(256, data)
    m.run(m.S("reuDetectSize"))
    check("16 MB, bank 127 = $%02X, bank 255 = $%02X: passes and restores" % (v127, v255),
          m.mem[m.S("reuFsEnabled")] == 0xA5 and m.reu.data == data)

# --- smaller REUs: halt with the message ---------------------------------------------
for banks in (128, 64, 32, 16, 8, 4, 2, 1):
    m = boot(banks)
    before = bytes(m.reu.data[:banks * 0x10000])
    m.run(m.S("reuDetectSize"), until=m.S("rdsHalt"))
    shown = bytes(m.mem[0x0400 + i] for i in range(len(MSG)))
    kb = banks * 64
    size = "%d MB" % (kb // 1024) if kb >= 1024 else "%d KB" % kb
    check("%s: halts with \"%s\" at $0400" % (size, MSG), shown == sc(MSG), shown)
    check("%s: reuFsInitBoot not reached" % size, m.mem[m.S("reuFsEnabled")] == 0xEE)
    check("%s: REU unchanged" % size, bytes(m.reu.data[:banks * 0x10000]) == before)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
