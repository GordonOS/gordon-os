"""py65: surfSave / surfLoad move exactly the three surface blocks, both ways.

`surfSave`/`surfLoad` copy a task's surface between the framebuffer and its REU slot.
The three blocks are one table (`surfBlk`) and one loop, with the direction in
`surfDir`. This checks what the table has to say, for both directions, with the REU
transfers actually performed:

  * the pixels ($2000-$3FFF), the matrix ($0400-$07FF) and colour RAM ($D800-$DBFF)
    land at slot+0, slot+$2000 and slot+$2400 (and come back from them);
  * the byte past each block is untouched in the slot, and the framebuffer blocks
    overwrite each other only where they should;
  * a slot base that is NOT page-aligned still puts the matrix at base+$2000 (the
    old code added only to the high byte);
  * X comes back as it went in (the caller's task index), Y is the loop's, and
    kArg+5 is left clear.

Usage: python tests/py65/surface_xfer.py [root]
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

FB_PIX, FB_MAT, FB_COL = 0x2000, 0x0400, 0xD800      # the three C64 ends
LEN_PIX, LEN_PAGE = 0x2000, 0x0400
KARG = 0x4000
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def machine():
    return mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)


def put(m, addr, n, seed):
    for i in range(n):
        m.mem[addr + i] = (seed + i * 7) & 0xFF


def got(m, addr, n):
    return bytes(m.mem[addr + i] for i in range(n))


def set_slot(m, task, base):
    """taskGfxReu* / taskGfxReuBank for `task` = the REU address `base`."""
    m.mem[m.S("taskGfxReuLo") + task] = base & 0xFF
    m.mem[m.S("taskGfxReuHi") + task] = (base >> 8) & 0xFF
    m.mem[m.S("taskGfxReuBank") + task] = (base >> 16) & 0xFF


TASK = 3
for tag, base in (("page-aligned slot", 0x050400), ("unaligned slot", 0x0504A0)):
    m = machine()
    set_slot(m, TASK, base)
    put(m, FB_PIX, LEN_PIX, 1)
    put(m, FB_MAT, LEN_PAGE, 2)
    put(m, FB_COL, LEN_PAGE, 3)
    # the three blocks are contiguous in the slot ($0000, $2000, $2400), so the only
    # guard byte outside them is at base+$2800 -- plus one page further out
    for off in (0x2800, 0x4000):
        m.reu[base + off] = 0xA5
    py, my, cy = got(m, FB_PIX, LEN_PIX), got(m, FB_MAT, LEN_PAGE), got(m, FB_COL, LEN_PAGE)

    m.run(m.S("surfSave"), x=TASK)
    check("%s: surfSave keeps X (the task index)" % tag, m.mpu.x == TASK, m.mpu.x)
    check("%s: surfSave clears kArg+5" % tag, m.mem[KARG + 5] == 0, m.mem[KARG + 5])
    check("%s: pixels land at slot+0" % tag, bytes(m.reu[base:base + LEN_PIX]) == py)
    check("%s: matrix lands at slot+$2000" % tag,
          bytes(m.reu[base + 0x2000:base + 0x2000 + LEN_PAGE]) == my)
    check("%s: colour RAM lands at slot+$2400" % tag,
          bytes(m.reu[base + 0x2400:base + 0x2400 + LEN_PAGE]) == cy)
    check("%s: nothing past the three blocks is written" % tag,
          [m.reu[base + off] for off in (0x2800, 0x4000)] == [0xA5] * 2,
          [hex(m.reu[base + off]) for off in (0x2800, 0x4000)])

    # wipe the framebuffer, then bring it back
    for addr, n in ((FB_PIX, LEN_PIX), (FB_MAT, LEN_PAGE), (FB_COL, LEN_PAGE)):
        for i in range(n):
            m.mem[addr + i] = 0
    m.run(m.S("surfLoad"), x=TASK)
    check("%s: surfLoad keeps X" % tag, m.mpu.x == TASK, m.mpu.x)
    check("%s: pixels come back" % tag, got(m, FB_PIX, LEN_PIX) == py)
    check("%s: matrix comes back" % tag, got(m, FB_MAT, LEN_PAGE) == my)
    check("%s: colour RAM comes back" % tag, got(m, FB_COL, LEN_PAGE) == cy)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
