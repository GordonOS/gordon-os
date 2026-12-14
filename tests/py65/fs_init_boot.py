"""py65 test of reuFsInitBoot (reu-fs.inc): the filesystem's boot set-up.

reuFsInitBoot stores constants: reuTotalBanks is its assembled 256, so the directory
base, the data base and the capacity never vary. Checked against the built kernel and
the shipped image:

* the directory base is bank 5 $9000, the data base bank 5 $D000;
* the capacity is $3000 + 242 full banks (6..247) -- the figure tools/build-reu.ps1
  writes into the image's slot 0, which the test reads back from reu/REU.bin;
* with the image's signature in slot 0 the FS is enabled ($A5); with it cleared (a first
  boot) it stays off (0) and nothing else changes;
* reuTotalBanks is still 256, the value the constants are for;
* the read of page 0 leaves reuDirPage naming it (the directory page tag, O3).

Usage: python tests/py65/fs_init_boot.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = bytearray(open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read())
DIR = 0x059000
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def boot(image):
    m = pk.Machine(prg, image, sym)
    S = m.S
    for name in ("reuFsDirBaseLo", "reuFsDataBaseLo", "reuFsCapacityLo"):
        m.poke(S(name), 0xEE, 0xEE, 0xEE)
    m.poke(S("reuFsEnabled"), 0xEE)
    m.run(S("reuFsInitBoot"))

    def three(name):
        a = S(name)
        return m.mem[a] | m.mem[a + 1] << 8 | m.mem[a + 2] << 16
    return {"dir": three("reuFsDirBaseLo"), "data": three("reuFsDataBaseLo"),
            "cap": three("reuFsCapacityLo"), "on": m.mem[S("reuFsEnabled")],
            "banks": m.mem[S("reuTotalBanks")] | m.mem[S("reuTotalBanks") + 1] << 8,
            "page": m.mem[S("reuDirPage")]}


image_cap = reu[DIR + 20] | reu[DIR + 21] << 8 | reu[DIR + 22] << 16
r = boot(reu)
check("directory base bank 5 $9000", r["dir"] == 0x059000, "$%06X" % r["dir"])
check("data base bank 5 $D000", r["data"] == 0x05D000, "$%06X" % r["data"])
check("capacity $3000 + 242 banks = $F23000", r["cap"] == 0x3000 + 242 * 0x10000, "$%06X" % r["cap"])
check("capacity equals the image's slot 0 (build-reu.ps1's figure)", r["cap"] == image_cap,
      "$%06X vs $%06X" % (r["cap"], image_cap))
check("signature present: FS enabled ($A5)", r["on"] == 0xA5, "$%02X" % r["on"])
check("reuTotalBanks is 256, the value the constants are for", r["banks"] == 256, r["banks"])
check("page 0 read: reuDirPage = 0", r["page"] == 0, r["page"])

blank = bytearray(reu)
blank[DIR + 1] = 0                                   # no signature: a first boot
r2 = boot(blank)
check("no signature: FS stays off (0)", r2["on"] == 0, "$%02X" % r2["on"])
check("no signature: bases and capacity as before",
      (r2["dir"], r2["data"], r2["cap"]) == (r["dir"], r["data"], r["cap"]), r2)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
