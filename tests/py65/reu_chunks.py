"""py65: the REU primitives move long transfers in pieces of REU_CHUNK (reuRun).

A transfer halts the CPU, and the NMI frame timer waits with it, so reuToC64, reuFromC64,
reuFillC64 and reuFillReu hand the trigger to reuRun, which sends a long transfer as pieces
of at most REU_CHUNK bytes (the REU leaves its addresses just past each piece). For every
primitive and a spread of lengths -- under, at and over one piece, odd remainders, a whole
8 KB surface -- this checks:
  * the data is what one transfer would have moved, and the byte after it is untouched;
  * every piece is at most REU_CHUNK, the pieces add up to the length, and there are
    ceil(length / REU_CHUNK) of them;
  * X and Y come back as they went in (callers keep their loop state there).

Usage: python tests/py65/reu_chunks.py [root]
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
CHUNK = 0x0400
KPTR, KARG = 0xF5, 0x4000
C64, REU_A = 0x8000, 0x031234                 # C64 side and REU side of each transfer
LENGTHS = (1, 255, 1023, 1024, 1025, 2048, 3000, 7680, 8192)
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def machine():
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    pieces = []
    last = {7: 0, 8: 0}
    m.mem.subscribe_to_write([0xDF07, 0xDF08], lambda a, v: last.__setitem__(a & 0xF, v))
    m.mem.subscribe_to_write([0xDF01], lambda a, v: pieces.append(last[7] | last[8] << 8))
    return m, pieces


def call(m, name, a=0):
    mpu = m.mpu
    m.run(m.S(name), a=a, x=0x77, y=0x66)
    return mpu.x, mpu.y


def pieces_ok(tag, pieces, length, extra=0):
    p = pieces[extra:]
    want = -(-length // CHUNK)
    check("%s: %d piece(s), none over %d bytes, adding up to the length" % (tag, want, CHUNK),
          len(p) == want and max(p) <= CHUNK and sum(p) == length, str(p))


for L in LENGTHS:
    # --- reuToC64: REU -> C64 ---
    m, pieces = machine()
    for i in range(L + 1):
        m.reu[REU_A + i] = (i * 7 + 3) & 0xFF
    m.mem[C64 + L] = 0xEE
    m.poke(KPTR, C64 & 0xFF, C64 >> 8)
    m.poke(KARG, REU_A & 0xFF, REU_A >> 8 & 0xFF, REU_A >> 16, L & 0xFF, L >> 8)
    x, y = call(m, "reuToC64")
    ok = all(m.mem[C64 + i] == (i * 7 + 3) & 0xFF for i in range(L)) and m.mem[C64 + L] == 0xEE
    check("reuToC64 %5d: the data, and nothing after it" % L, ok)
    pieces_ok("reuToC64 %5d" % L, pieces, L)
    check("reuToC64 %5d: X and Y kept" % L, (x, y) == (0x77, 0x66), "%02x %02x" % (x, y))

    # --- reuFromC64: C64 -> REU ---
    m, pieces = machine()
    for i in range(L):
        m.mem[C64 + i] = (i * 5 + 1) & 0xFF
    m.reu[REU_A + L] = 0xEE
    m.poke(KPTR, C64 & 0xFF, C64 >> 8)
    m.poke(KARG, REU_A & 0xFF, REU_A >> 8 & 0xFF, REU_A >> 16, L & 0xFF, L >> 8)
    x, y = call(m, "reuFromC64")
    ok = all(m.reu[REU_A + i] == (i * 5 + 1) & 0xFF for i in range(L)) and m.reu[REU_A + L] == 0xEE
    check("reuFromC64 %5d: the data, and nothing after it" % L, ok)
    pieces_ok("reuFromC64 %5d" % L, pieces, L)
    check("reuFromC64 %5d: X and Y kept" % L, (x, y) == (0x77, 0x66), "%02x %02x" % (x, y))

    # --- reuFillC64: A -> C64, length in kArg/kArg+1 (one byte to the bounce first) ---
    m, pieces = machine()
    m.mem[C64 + L] = 0xEE
    m.poke(KPTR, C64 & 0xFF, C64 >> 8)
    m.poke(KARG, L & 0xFF, L >> 8)
    x, y = call(m, "reuFillC64", a=0x5A)
    ok = all(m.mem[C64 + i] == 0x5A for i in range(L)) and m.mem[C64 + L] == 0xEE
    check("reuFillC64 %5d: filled, and nothing after it" % L, ok)
    pieces_ok("reuFillC64 %5d" % L, pieces, L, extra=1)
    check("reuFillC64 %5d: X and Y kept" % L, (x, y) == (0x77, 0x66), "%02x %02x" % (x, y))

    # --- reuFillReu: A -> REU, length in kArg+3/kArg+4 ---
    m, pieces = machine()
    m.reu[REU_A + L] = 0xEE
    m.poke(KARG, REU_A & 0xFF, REU_A >> 8 & 0xFF, REU_A >> 16, L & 0xFF, L >> 8)
    x, y = call(m, "reuFillReu", a=0xA5)
    ok = all(m.reu[REU_A + i] == 0xA5 for i in range(L)) and m.reu[REU_A + L] == 0xEE
    check("reuFillReu %5d: filled, and nothing after it" % L, ok)
    pieces_ok("reuFillReu %5d" % L, pieces, L)
    check("reuFillReu %5d: X and Y kept" % L, (x, y) == (0x77, 0x66), "%02x %02x" % (x, y))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
