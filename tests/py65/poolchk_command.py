"""py65: poolchk command recomputes poolBitmap from the kernel tables.

Runs the built tasks-out/poolchk.bin through the CTask harness with fixture
kernel tables and checks the OK/MISMATCH report and free-run statistics.
"""
import os
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from py65c import CTask  # noqa: E402


def constants(path):
    out = {}
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"\s*\.const\s+(\w+)\s*=\s*\$([0-9a-fA-F]+)", line)
        if m:
            out[m.group(1)] = int(m.group(2), 16)
    return out


KD = constants(os.path.join(ROOT, "src", "tasks", "kernel-data.inc"))
MAX_DYN_TASKS, MAX_MALLOC_BLOCKS, MAX_LIBS = 8, 8, 16
POOL_PAGES = 115
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def fresh():
    t = CTask(ROOT, "poolchk", page=0x60, slot=1, is_com=True)
    m = t.mem
    for i in range(MAX_DYN_TASKS):
        m[KD["dynTaskId"] + i] = 0xFF
        m[KD["dynTaskFlags"] + i] = 0
        m[KD["dynTaskResidency"] + i] = 0xFF
        m[KD["dynTaskStartPage"] + i] = 0xFF
        m[KD["dynTaskPageCount"] + i] = 0
        m[KD["dynTaskRamStartPage"] + i] = 0xFF
        m[KD["dynTaskRamPages"] + i] = 0
        m[KD["resStartPage"] + i] = 0xFF
        m[KD["resPageCount"] + i] = 0
        m[KD["mallocOwner"] + i] = 0xFF
        m[KD["mallocStartPage"] + i] = 0
        m[KD["mallocPages"] + i] = 0
        m[KD["mallocSwapped"] + i] = 0
    for i in range(MAX_LIBS):
        m[KD["libStartPage"] + i] = 0xFF
        m[KD["libPages"] + i] = 0
    for i in range((POOL_PAGES + 7) >> 3):
        m[KD["poolBitmap"] + i] = 0
    return t


def set_bitmap(m, pages):
    for i in range((POOL_PAGES + 7) >> 3):
        m[KD["poolBitmap"] + i] = 0
    for p in pages:
        m[KD["poolBitmap"] + (p >> 3)] |= 1 << (p & 7)


def populate(t):
    """Libraries, normal/shared/swapped tasks, program RAM and malloc blocks."""
    m = t.mem
    # libraries: 0 -> 3 pages at 10; 5 -> 2 pages at 20
    m[KD["libStartPage"] + 0], m[KD["libPages"] + 0] = 10, 3
    m[KD["libStartPage"] + 5], m[KD["libPages"] + 5] = 20, 2
    # dyn slot 0: normal task 2 pages at 30
    m[KD["dynTaskId"] + 0] = 1
    m[KD["dynTaskStartPage"] + 0], m[KD["dynTaskPageCount"] + 0] = 30, 2
    # dyn slots 1 and 2: shared record 0, 2 pages at 40 (counted once)
    m[KD["dynTaskId"] + 1], m[KD["dynTaskId"] + 2] = 2, 3
    m[KD["dynTaskResidency"] + 1] = 0
    m[KD["dynTaskResidency"] + 2] = 0
    m[KD["resStartPage"] + 0], m[KD["resPageCount"] + 0] = 40, 2
    # dyn slot 3: swapped task -- no pages
    m[KD["dynTaskId"] + 3] = 4
    m[KD["dynTaskFlags"] + 3] = 0x80
    m[KD["dynTaskStartPage"] + 3], m[KD["dynTaskPageCount"] + 3] = 50, 2
    # dyn slot 4: normal task 1 page at 60 + program RAM 2 pages at 70
    m[KD["dynTaskId"] + 4] = 5
    m[KD["dynTaskStartPage"] + 4], m[KD["dynTaskPageCount"] + 4] = 60, 1
    m[KD["dynTaskRamStartPage"] + 4], m[KD["dynTaskRamPages"] + 4] = 70, 2
    # dyn slot 5: swapped program RAM (start $FF) -- no pages
    m[KD["dynTaskId"] + 5] = 6
    m[KD["dynTaskRamStartPage"] + 5], m[KD["dynTaskRamPages"] + 5] = 0xFF, 2
    # malloc: one active 2 pages at 80, one swapped off, one empty
    m[KD["mallocOwner"] + 0] = 2
    m[KD["mallocStartPage"] + 0], m[KD["mallocPages"] + 0] = 80, 2
    m[KD["mallocOwner"] + 1] = 3
    m[KD["mallocStartPage"] + 1], m[KD["mallocPages"] + 1] = 90, 1
    m[KD["mallocSwapped"] + 1] = 1
    return [10, 11, 12, 20, 21, 30, 31, 40, 41, 60, 70, 71, 80, 81]


t = fresh()
out = t.run()
check("empty pool reports OK and one 115-page free run",
      out == "POOLAUDIT OK\nUSED 0 FREE 115 RUNS 1 MAX 115", out)

t = fresh()
pages = populate(t)
set_bitmap(t.mem, pages)
out = t.run()
check("all table categories and shared-record dedup match poolBitmap",
      out == "POOLAUDIT OK\nUSED 14 FREE 101 RUNS 8 MAX 33", out)

t = fresh()
populate(t)
set_bitmap(t.mem, [p for p in pages if p != 10])
t.mem[KD["poolBitmap"] + 0] |= 1          # stray bit at page 0
out = t.run()
check("missing and stray bitmap bits are counted as mismatches",
      out == "POOLAUDIT MISMATCH 2\nUSED 14 FREE 101 RUNS 8 MAX 33", out)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
