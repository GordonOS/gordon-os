"""py65 test of allocFromPool (dynload.inc): the pool page allocator.

Checked against a model of the rule it implements, on the built kernel:

* lowest fit (dlAllocHi = 0) returns the lowest start of a free run of `pages`,
  highest fit (dlAllocHi = 1) the highest; C=1 and an unchanged bitmap when there is
  no such run; on success exactly that run's bits are set and no other;
* 0 pages and more than POOL_PAGES are refused;
* over 600 random layouts (sparse, dense, clustered) and every request size that
  matters for them, plus the layouts the loader meets -- an empty pool, the shell at
  the bottom and a library at the top, a run one page short;
* a failing search over a fragmented pool stays cheap: the candidate walk skips
  past the used page it finds instead of re-reading a window per start.

Usage: python tests/py65/pool_alloc.py [root]
"""
import os
import random
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import py65kernel as pk  # noqa: E402

prg = open(os.path.join(ROOT, "build", "gordon-os.prg"), "rb").read()
sym = pk.load_symbols(os.path.join(ROOT, "build", "main.sym"))
reu = open(os.path.join(ROOT, "reu", "REU.bin"), "rb").read()
m = pk.Machine(prg, reu, sym)
S = m.S
P = 115                                    # POOL_PAGES
NBYTES = 15                                # POOL_BITMAP_BYTES
MASKS = [m.mem[S("bitMasks") + i] for i in range(8)]
fails = 0
worst_fail = 0


def check(name, cond, detail=""):
    global fails
    if not cond:
        print("FAIL " + name + "  -- " + str(detail))
        fails += 1
    return cond


def to_bitmap(used):
    bm = [0] * NBYTES
    for pg in used:
        bm[pg >> 3] |= MASKS[pg & 7]
    return bm


def model(used, n, hi):
    if n == 0 or n > P:
        return None
    starts = range(P - n, -1, -1) if hi else range(0, P - n + 1)
    for s in starts:
        if not any(p in used for p in range(s, s + n)):
            return s
    return None


def alloc(used, n, hi):
    m.poke(S("poolBitmap"), *to_bitmap(used))
    m.poke(S("dlAllocHi"), 1 if hi else 0)
    cyc = m.run(S("allocFromPool"), x=n)
    ok = not (m.mpu.p & 1)
    bm = [m.mem[S("poolBitmap") + i] for i in range(NBYTES)]
    return (m.mpu.a if ok else None), bm, cyc


def case(used, n, hi):
    global worst_fail
    want = model(used, n, hi)
    got, bm, cyc = alloc(used, n, hi)
    tag = "%s n=%d used=%d" % ("hi" if hi else "lo", n, len(used))
    if not check(tag + " start", got == want, (got, want)):
        return
    after = set(used) if want is None else set(used) | set(range(want, want + n))
    check(tag + " bitmap", bm == to_bitmap(after), "bits differ")
    if want is None:
        worst_fail = max(worst_fail, cyc)


rnd = random.Random(1983)
layouts = [set(), set(range(24)) | set(range(90, 115)), {62} | set(range(90, 115)),
           set(range(40, 45)) | set(range(75, 115)), {i for i in range(0, 115, 10)}]
for _ in range(200):
    layouts.append({p for p in range(P) if rnd.random() < 0.1})
for _ in range(200):
    layouts.append({p for p in range(P) if rnd.random() < 0.5})
for _ in range(200):                                   # tasks at the bottom, libs at the top
    used = set()
    a = rnd.randrange(0, 60)
    used |= set(range(0, a))
    for _ in range(rnd.randrange(0, 4)):
        s = rnd.randrange(0, P)
        used |= set(range(s, min(P, s + rnd.randrange(1, 30))))
    used |= set(range(P - rnd.randrange(0, 40), P))
    layouts.append(used)

cases = 0
for used in layouts:
    free = P - len(used)
    sizes = {1, 2, 3, 5, 8, 17, 25, 63, P, P + 1, 0}
    sizes |= {max(1, free), max(1, free - 1), min(P, free + 1)}
    for n in sorted(sizes):
        for hi in (False, True):
            case(used, n, hi)
            cases += 1
print("%d allocations on %d layouts against the model" % (cases, len(layouts)))
check("a failing search stays under 12k cycles (was ~144k)", worst_fail < 12000, worst_fail)
print("worst failing search: %d cycles" % worst_fail)
print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
