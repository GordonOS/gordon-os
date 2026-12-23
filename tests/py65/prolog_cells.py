"""py65 test of the prolog task's data model: the atom table, the heap and the cells.

The built tasks-out/prolog.bin is booted to its prompt by tools/py65prolog.py's
Machine, which then calls the routines by their labels (plAtomIntern, plMkNum,
plAllocCells, plDeref ...) with the kernel API served from Python. What is checked:

* atom interning is idempotent and a name is a match only in full -- "alpha" twice is
  one atom, and "alphb" (same length) and "a" (a prefix) are atoms of their own;
* the atom table fills to its cap and the next new name is refused, while a name it
  already holds is still found;
* a LONG is three cells, and its two value words round-trip through the heap; a value
  that fits 13 bits is an INT, the canonical form;
* deref follows a three-link chain to the atom at its end, and an unbound variable (a
  cell holding a REF to itself) is left alone;
* the heap fills to its last cell -- the bitmap's bytes x 8 -- and the next allocation
  reports the heap full;
* the task prints the out-of-memory message and leaves when kMalloc cannot give
  it the block.

Usage: python tests/py65/prolog_cells.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Machine, Session  # noqa: E402

TAG_REF, TAG_ATM, TAG_INT, TAG_LONG = 0x0000, 0x4000, 0x6000, 0x8000
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def mknum(m, value):
    """plMkNum on a 32-bit value: the cell value, or None when the heap is full."""
    value &= 0xFFFFFFFF
    m.set_word("plzV", value & 0xFFFF)
    m.set_word("plzW", value >> 16)
    if m.call("plMkNum"):
        return None
    return m.word("plzV")


def alloc(m, n):
    """plAllocCells: the first cell's index, or None when the heap is full."""
    if m.call("plAllocCells", a=n):
        return None
    return m.word("plzIdx")


# --- the atom table ---------------------------------------------------------
m = Machine().boot()
count0 = m.byte("PL_S_ATOMCOUNT")
alpha = m.atom("alpha")
check("a new name gets the next id", alpha == count0, (alpha, count0))
check("the same name again is the same id", m.atom("alpha") == alpha)
alphb = m.atom("alphb")
a = m.atom("a")
check("a same-length name and a prefix are atoms of their own",
      len({alpha, alphb, a}) == 3 and m.byte("PL_S_ATOMCOUNT") == count0 + 3,
      (alpha, alphb, a))

full = Machine().boot()
n = full.byte("PL_S_ATOMCOUNT")
got = None
while True:
    got = full.atom("z%d" % n)
    if got is None:
        break
    n += 1
cap = full.byte("PL_S_ATOMCOUNT")
check("the atom table fills to its cap (255 ids, or the name pool's end) and then"
      " refuses a new name", got is None and cap <= 255, cap)
check("... while a name it holds is still found", full.atom("z%d" % (cap - 1)) == cap - 1)

# --- numbers ----------------------------------------------------------------
top = m.word("plzHeapTop")
v = mknum(m, 100000)
cells = (m.word("plzHeapTop") - top) // 2
idx = v & 0x1FFF
check("a LONG is three cells", cells == 3, cells)
check("the LONG cell is tagged and names the first of the three",
      v & 0xE000 == TAG_LONG and m.cell(idx) == v, hex(v))
check("its two value words round-trip: 100000 = $0001:86A0",
      (m.cell(idx + 1), m.cell(idx + 2)) == (0x86A0, 0x0001),
      (hex(m.cell(idx + 1)), hex(m.cell(idx + 2))))
top = m.word("plzHeapTop")
check("4095 and -4096 are INTs, and take no cell",
      mknum(m, 4095) == TAG_INT | 0x0FFF and mknum(m, -4096) == TAG_INT | 0x1000
      and m.word("plzHeapTop") == top)
check("4096 and -4097 are LONGs", mknum(m, 4096) & 0xE000 == TAG_LONG
      and mknum(m, -4097) & 0xE000 == TAG_LONG)

# --- deref ------------------------------------------------------------------
base = alloc(m, 3)
m.set_cell(base, TAG_REF | (base + 1))
m.set_cell(base + 1, TAG_REF | (base + 2))
m.set_cell(base + 2, TAG_ATM | alpha)
check("deref follows a three-link chain to the atom at its end",
      m.deref(TAG_REF | base) == TAG_ATM | alpha)
var = alloc(m, 1)
m.set_cell(var, TAG_REF | var)
check("deref leaves an unbound variable (a REF to its own cell) alone",
      m.deref(TAG_REF | var) == TAG_REF | var)

# --- the heap's end -----------------------------------------------------------
h = Machine().boot()
start = alloc(h, 1)
got = 1
while alloc(h, 1) is not None:
    got += 1
heap_cells = (h.word("plzHeapLim") - 1 - h.word("plzHeapBase")) // 2
check("the heap fills to its last cell: every cell from the first free one",
      start + got == heap_cells, (start, got, heap_cells))
check("the next allocation reports the heap full (C=1)", h.call("plAllocCells", a=1))

# --- no block ---------------------------------------------------------------
s3 = Session(["halt."], no_malloc=True)
text = s3.run()
check("no kMalloc block: prints the out-of-memory message and the task leaves",
      text.strip() == "? no memory - press a key" and s3.exited
      and s3.calls[-1] == ("syscall", 0),
      repr(text) + " " + str(s3.calls))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
