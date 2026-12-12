"""C2 under py65: `reuDmaRange` across a bank boundary.

Usage: python tests/py65/reu_banks.py [root]

The REU's 24-bit address is what makes a range transfer interesting: the C64 side
increments a 16-bit address, so a run that starts near the end of a 64 KB bank has to
be split, and the kernel does that itself (`rdrSplit`, one DMA per bank). A range
that silently wrapped, or that dropped the last partial chunk, would look like a
truncated file or a garbled glyph -- and it would do it only for some files, which is
the worst kind of bug to find on the machine.

So: fill the emulated REU, transfer a range that crosses a boundary, and compare the
C64 destination with the REU bytes in order. There is no two-boundary case: a range
that spans more than one bank is more than 64 KB long, and the C64 destination is
16-bit, so such a transfer cannot have a RAM destination at all -- the kernel's own
callers move at most one binary (17 KB). What the chunk loop does with a large
remainder is covered by the 16 KB case below.

The FS offset is what a caller passes, so the boundary is reached through
    absolute = FS offset + $5D000          (data base: bank 5, offset $D000)
and the cases below pick FS offsets whose absolute address lands just below $10000,
just below $20000, and exactly on a bank start.
"""
import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("mc", os.path.join(ROOT, "tools", "measure-cycles.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = mc.load_symbols(os.path.join(ROOT, "build", "main.sym"))
fails = 0

DATA_BASE = 0x5D000                  # bank 5, offset $D000 (reu-fs.inc)
# A destination inside the pool: it is runtime RAM, nothing is loaded there, and it is
# the only 16 KB+ run in C64 space that is not the kernel, the screen or the I/O area.
DEST = 0x5300


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def boot():
    """A machine whose REU holds a byte pattern in absolute address order."""
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    for a in range(0, 0x200000):                 # banks 0-31, where the cases below live
        m.reu[a] = (a * 7 + 3) & 0xFF
    return m


def xfer(m, fs_offset, length, kptr=DEST):
    """Call reuDmaRange; returns (before, after, cycles, DMAs, state after)."""
    S = sym
    m.poke(S["reuFsPtr"], fs_offset & 0xFF, fs_offset >> 8 & 0xFF, fs_offset >> 16 & 0xFF)
    m.poke(S["reuFsRemain"], 0xAB, 0xCD)                 # must come back unchanged
    m.poke(0x4006, length & 0xFF, length >> 8)           # kArg+6/+7 = length
    m.poke(0xF5, kptr & 0xFF, kptr >> 8)                 # kPtr = destination
    window = max(0x200, length + 0x10)
    before = bytes(m.mem[DEST + i] for i in range(window))
    cycles = m.run(S["reuDmaRange"])
    after = bytes(m.mem[DEST + i] for i in range(window))
    state = {
        "kptr": m.mem[0xF5] | m.mem[0xF6] << 8,
        "fsptr": bytes(m.mem[S["reuFsPtr"] + i] for i in range(3)),
        "remain": bytes(m.mem[S["reuFsRemain"] + i] for i in range(2)),
        "len": bytes(m.mem[0x4006 + i] for i in range(2)),
    }
    return before, after, cycles, m.dmas, state


def expect(m, fs_offset, length, name):
    """Transfer `length` bytes at `fs_offset` and compare with the REU's own bytes."""
    before, after, cycles, dmas, state = xfer(m, fs_offset, length)
    want = bytes(m.reu[DATA_BASE + fs_offset + i] for i in range(length))
    got = after[:length]
    check(name, got == want,
          "first mismatch at %s" % (next((i for i in range(length) if got[i] != want[i]), None)
                                    if got != want else ""))
    # A byte that happens to arrive equal to what was already there is not evidence
    # either way, so the end of the write is checked instead: the 16 bytes after the
    # range must be exactly as they were.
    check("  ...and nothing past the end of the range",
          after[length:length + 16] == before[length:length + 16])
    check("  ...kPtr came back as it arrived ($%04X)" % DEST, state["kptr"] == DEST,
          hex(state["kptr"]))
    check("  ...reuFsPtr, reuFsRemain and the length are unchanged",
          state["fsptr"] == bytes((fs_offset & 0xFF, fs_offset >> 8 & 0xFF, fs_offset >> 16 & 0xFF))
          and state["remain"] == b"\xAB\xCD"
          and state["len"] == bytes((length & 0xFF, length >> 8)),
          str(state))
    return dmas


# ---------------------------------------------------------------- one bank, no split
m = boot()
dmas = expect(m, 0x1000, 0x40, "a 64-byte range inside a bank copies byte for byte")
check("  ...in one DMA", dmas == 1, "%d DMAs" % dmas)

# ---------------------------------------------------------------- one boundary
# FS 0x2FF0 + $5D000 = $5FFF0 -> bank 5 offset $FFF0: 16 bytes left in the bank
m = boot()
dmas = expect(m, 0x2FF0, 0x20, "a 32-byte range across a bank boundary copies byte for byte")
check("  ...in two DMAs (16 bytes, then 16)", dmas == 2, "%d DMAs" % dmas)

# a length that ends exactly on the boundary is still one chunk of the whole range
m = boot()
dmas = expect(m, 0x2FF0, 0x10, "a range that ends exactly on the boundary")
check("  ...in one DMA", dmas == 1, "%d DMAs" % dmas)

# one byte either side of the boundary
m = boot()
dmas = expect(m, 0x2FFF, 0x2, "two bytes straddling the boundary")
check("  ...in two DMAs", dmas == 2, "%d DMAs" % dmas)

# ---------------------------------------------------------------- a big remainder after the split
# FS 0x2FF0 -> $FFF0 in bank 5: the first chunk is 16 bytes, the remaining ~16 KB is
# the loop's other arm, in the next bank -- and as one transfer of 16,368 bytes it goes
# as REU_CHUNK pieces (reuRun): 16 of them, so 17 DMAs in all
m = boot()
dmas = expect(m, 0x2FF0, 0x4000, "a 16 KB range across one boundary, 16 bytes in the first bank")
check("  ...in 17 DMAs (16 bytes, then 16 pieces of at most 1 KB)", dmas == 17, "%d DMAs" % dmas)

# ---------------------------------------------------------------- a range that starts on a bank boundary
# FS 0x3000 + $5D000 = $60000 -> bank 6 offset 0: the single-DMA shortcut
m = boot()
dmas = expect(m, 0x3000, 0x100, "a range starting exactly on a bank boundary")
check("  ...in one DMA (absolute address 0 -> the whole remainder at once)", dmas == 1,
      "%d DMAs" % dmas)

# ---------------------------------------------------------------- zero length
m = boot()
before, after, cycles, dmas, state = xfer(m, 0x2FF0, 0)
check("a 0-byte range writes nothing and starts no DMA", before == after and dmas == 0,
      "%d DMAs" % dmas)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
