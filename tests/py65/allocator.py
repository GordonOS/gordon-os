"""C2 under py65: the pool allocator and kMalloc/kFree, checked against the bitmap.

Usage: python tests/py65/allocator.py [root]

What it pins is the bookkeeping, not the arithmetic: which page a request lands on,
that a free clears exactly its own run, and that a block's page count is the one the
caller asked for. That last one is the shape of a whole class of pool bug -- a count
read from a clobbered register either strands pages in the bitmap or clears the run
ABOVE the block, which is another owner's.

Every constant it needs is derived from the build rather than restated: the pool's
page count comes from the largest request an empty pool grants, POOL_BASE from the
kPtr a block at page 0 returns, the block table's size from the gap between
mallocOwner and mallocStartPage, and the per-owner cap from the largest block
kMalloc will make.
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


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def boot():
    """A machine with an empty pool and an empty malloc table."""
    m = mc.Machine(prg, bytearray(16 * 1024 * 1024), sym)
    S = m.sym                                          # the label -> address dict
    m.poke(0xFD, 1)                                    # curTask = 1 (the owner)
    for b in range(S["mallocStartPage"] - S["mallocOwner"]):
        m.poke(S["mallocOwner"] + b, 0xFF)             # every entry free
    m.poke(S["mallocCount"], 0)
    m.poke(S["dlAllocHi"], 0)
    return m, S


def call(m, addr, a=0, x=0, y=0, p=0x24):
    mpu = m.mpu
    mpu.sp = 0xFF
    m.push((mc.SENTINEL - 1) >> 8)
    m.push((mc.SENTINEL - 1) & 0xFF)
    mpu.a, mpu.x, mpu.y, mpu.pc, mpu.p = a, x, y, addr, p
    for _ in range(200000):
        if mpu.pc == mc.SENTINEL:
            return mpu
        mpu.step()
    raise SystemExit("did not return from $%04X (pc=$%04X)" % (addr, mpu.pc))


def used(m, S):
    """The set of pages the bitmap calls used. Never read past the bitmap: the next
    byte after it is mallocOwner, and a bit of $FF there reads as a used page."""
    out = set()
    for pg in range(PAGES):
        if m.mem[S["poolBitmap"] + (pg >> 3)] & (1 << (pg & 7)):
            out.add(pg)
    return out


def mark(m, S, pages):
    for pg in pages:
        a = S["poolBitmap"] + (pg >> 3)
        m.poke(a, m.mem[a] | (1 << (pg & 7)))


def alloc(m, S, pages, hi=0):
    """allocFromPool: (carry, startPage)."""
    m.poke(S["dlAllocHi"], hi)
    mpu = call(m, S["allocFromPool"], x=pages)
    return bool(mpu.p & 1), mpu.a


def free(m, S, start, pages):
    mpu = call(m, S["freeFromPool"], x=start, y=pages)
    return bool(mpu.p & 1)


# ---------------------------------------------------------------- the pool's size
def pool_pages():
    lo, hi = 1, 255
    while lo < hi:
        mid = (lo + hi + 1) // 2
        m, S = boot()
        carry, _ = alloc(m, S, mid)
        if carry:
            hi = mid - 1
        else:
            lo = mid
    return lo


PAGES = pool_pages()
check("an empty pool grants a run of %d pages and no more" % PAGES,
      PAGES >= 100, "got %d" % PAGES)

# ---------------------------------------------------------------- first fit, from the bottom
m, S = boot()
carry, start = alloc(m, S, 3)
check("empty pool: 3 pages land at page 0", not carry and start == 0, "carry=%s start=%s" % (carry, start))
check("  ...and exactly pages 0-2 are marked", used(m, S) == {0, 1, 2}, str(sorted(used(m, S))))
carry, start = alloc(m, S, 2)
check("next request continues at page 3", not carry and start == 3, "carry=%s start=%s" % (carry, start))
check("  ...bitmap holds 0-4", used(m, S) == {0, 1, 2, 3, 4}, str(sorted(used(m, S))))

# ---------------------------------------------------------------- a hole is reused, first fit
check("free (3, 2) succeeds", not free(m, S, 3, 2))
check("  ...clears exactly pages 3-4", used(m, S) == {0, 1, 2}, str(sorted(used(m, S))))
carry, start = alloc(m, S, 2)
check("2 pages reuse the hole at page 3", not carry and start == 3, "carry=%s start=%s" % (carry, start))

# ---------------------------------------------------------------- a free clears its own run, and only that
m, S = boot()
alloc(m, S, 2)                                          # a: 0-1
alloc(m, S, 3)                                          # b: 2-4
free(m, S, 0, 2)
check("freeing block a leaves block b's pages 2-4 used", used(m, S) == {2, 3, 4}, str(sorted(used(m, S))))
free(m, S, 2, 3)
check("freeing block b leaves the pool empty", used(m, S) == set(), str(sorted(used(m, S))))

# ---------------------------------------------------------------- no run of that size
m, S = boot()
mark(m, S, {0, 2, 4})                                   # runs: 1, 3, 5..end
carry, start = alloc(m, S, 2)
check("with pages 0/2/4 used, 2 pages land at page 5", not carry and start == 5, "carry=%s start=%s" % (carry, start))
m, S = boot()
mark(m, S, {i for i in range(PAGES) if i % 2 == 0})
carry, _ = alloc(m, S, 2)
check("an every-other-page pool has no 2-page run", carry, "carry=%s" % carry)

# ---------------------------------------------------------------- the refused requests
m, S = boot()
carry, _ = alloc(m, S, 0)
check("a 0-page request is refused (allocFromPool defends its contract)", carry)
check("  ...and marks nothing", used(m, S) == set(), str(sorted(used(m, S))))
carry, _ = alloc(m, S, PAGES + 1)
check("one page more than the pool is refused", carry)
check("  ...and marks nothing", used(m, S) == set(), str(sorted(used(m, S))))
carry, start = alloc(m, S, PAGES)
check("the whole pool fits once", not carry and start == 0, "carry=%s start=%s" % (carry, start))
carry, _ = alloc(m, S, 1)
check("  ...after which nothing fits", carry)

# ---------------------------------------------------------------- allocFromPool echoes the count
m, S = boot()
alloc(m, S, 7)
check("allocFromPool leaves the request in kArg+4 (never read it from X -- X is clobbered)",
      m.mem[0x4004] == 7, "kArg+4=%d" % m.mem[0x4004])

# ---------------------------------------------------------------- top-down placement
m, S = boot()
carry, start = alloc(m, S, 4, hi=1)
check("with dlAllocHi set, 4 pages land at the top (%d)" % (PAGES - 4),
      not carry and start == PAGES - 4, "carry=%s start=%s" % (carry, start))
carry, start = alloc(m, S, 2, hi=1)
check("  ...and the next 2 pages below them (%d)" % (PAGES - 6),
      not carry and start == PAGES - 6, "carry=%s start=%s" % (carry, start))
check("  ...marking exactly those 6 pages",
      used(m, S) == set(range(PAGES - 6, PAGES)), str(sorted(used(m, S))))

# ---------------------------------------------------------------- kMalloc / kFree
BLOCKS = S["mallocStartPage"] - S["mallocOwner"]
check("the block table has %d entries" % BLOCKS, BLOCKS == 8, "got %d" % BLOCKS)


def kmalloc(m, S, pages):
    mpu = call(m, S["kMallocImpl"], a=pages)
    kptr = m.mem[0xF5] | m.mem[0xF6] << 8               # kPtr ($F5-$F6)
    return bool(mpu.p & 1), kptr


def kfree(m, S, addr):
    m.poke(0xF5, addr & 0xFF, addr >> 8)                # kPtr = the block
    mpu = call(m, S["kFreeImpl"])
    return bool(mpu.p & 1)


m, S = boot()
carry, kptr0 = kmalloc(m, S, 3)
check("kMalloc(3) succeeds", not carry)
check("  ...at page 0, so kPtr is POOL_BASE ($%04X)" % kptr0, kptr0 & 0xFF == 0, hex(kptr0))
POOL_BASE = kptr0
check("  ...the bitmap holds pages 0-2", used(m, S) == {0, 1, 2}, str(sorted(used(m, S))))
check("  ...the table says {owner 1, page 0, 3 pages}",
      (m.mem[S["mallocOwner"]], m.mem[S["mallocStartPage"]], m.mem[S["mallocPages"]]) == (1, 0, 3),
      "%s" % str([m.mem[S["mallocOwner"]], m.mem[S["mallocStartPage"]], m.mem[S["mallocPages"]]]))
check("  ...mallocCount is 1", m.mem[S["mallocCount"]] == 1)

carry, kptr1 = kmalloc(m, S, 2)
check("kMalloc(2) gets the next run at page 3", not carry and kptr1 == POOL_BASE + 3 * 256, hex(kptr1))

check("kFree of the first block succeeds", not kfree(m, S, kptr0))
check("  ...clears only its pages 0-2", used(m, S) == {3, 4}, str(sorted(used(m, S))))
check("  ...and empties its table entry", m.mem[S["mallocOwner"]] == 0xFF)
check("  ...mallocCount back to 1", m.mem[S["mallocCount"]] == 1)
check("  ...while the second block still says 2 pages (the count came from kArg+4)",
      m.mem[S["mallocPages"] + 1] == 2, "%d" % m.mem[S["mallocPages"] + 1])

check("kFree of an address that is not a block is refused", kfree(m, S, POOL_BASE + 10 * 256))
check("kFree of the second block succeeds", not kfree(m, S, kptr1))
check("  ...and the pool is empty again", used(m, S) == set(), str(sorted(used(m, S))))

m, S = boot()
check("kMalloc(0) is refused", kmalloc(m, S, 0)[0])
check("  ...and marks nothing", used(m, S) == set(), str(sorted(used(m, S))))

# the per-owner cap (MAX_MALLOC_PAGES), probed rather than restated: 64 pages fit an
# empty pool and 65 do not, so the cap is 64 -- not the pool, which holds PAGES
m, S = boot()
check("kMalloc(64) fits an empty pool (the per-owner cap)", not kmalloc(m, S, 64)[0])
m, S = boot()
check("kMalloc(65) is refused by the cap, not by the pool", kmalloc(m, S, 65)[0])

# ---------------------------------------------------------------- freeMallocBlocks (exit/kill)
m, S = boot()
carry, a0 = kmalloc(m, S, 2)                            # slot 1: pages 0-1
carry, a1 = kmalloc(m, S, 1)                            # slot 1: page 2
m.poke(0xFD, 2)                                         # another owner
carry, b0 = kmalloc(m, S, 2)                            # slot 2: pages 3-4
check("three blocks across two owners", used(m, S) == {0, 1, 2, 3, 4}, str(sorted(used(m, S))))
call(m, S["freeMallocBlocks"], x=1)                     # what dynFree does for a dying task
check("freeMallocBlocks(1) frees slot 1's two blocks", used(m, S) == {3, 4}, str(sorted(used(m, S))))
check("  ...and leaves slot 2's block alone", [m.mem[S["mallocOwner"] + i] for i in range(BLOCKS)].count(2) == 1,
      str([m.mem[S["mallocOwner"] + i] for i in range(BLOCKS)]))
check("  ...mallocCount 3 -> 1", m.mem[S["mallocCount"]] == 1, "%d" % m.mem[S["mallocCount"]])
call(m, S["freeMallocBlocks"], x=2)
check("freeMallocBlocks(2) frees the rest", used(m, S) == set(), str(sorted(used(m, S))))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
