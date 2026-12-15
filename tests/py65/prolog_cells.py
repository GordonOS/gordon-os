"""py65 test of the prolog task's data model: the atom table, the heap and the cells.

The built tasks-out/prolog.bin answers the hidden `selftest.` line with a few hex
lines (see plSelfTest in src/tasks/dynamic/prolog.inc), and tools/py65prolog.py serves
the kernel API. What is checked:

* atom interning is idempotent and a name is a match only in full -- "alpha" twice is
  one atom, and "alphb" (same length) and "a" (a prefix) are atoms of their own;
* a LONG is three cells, and its two value words round-trip through the heap;
* deref follows a three-link chain to the atom at its end, and an unbound variable (a
  cell holding a REF to itself) is left alone;
* the heap fills to the last cell -- 4608 of them, the bitmap's 576 bytes x 8 -- and
  the next allocation reports the heap full;
* a run of the selftest leaves nothing behind: it reports the same again;
* the task leaves at once, having printed nothing, when kMalloc cannot give it the
  block.

Usage: python tests/py65/prolog_cells.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def selftest(reply):
    """The selftest's reply as name -> the hex fields after it."""
    out = {}
    for line in reply.strip().splitlines():
        fields = line.split()
        if fields:
            out[fields[0]] = fields[1:]
    return out


s = Session(["selftest.", "halt."])
s.run()
st = selftest(s.replies[0])
check("the selftest answered every check",
      {"atoms", "ids", "long", "chain", "unbound", "oom"} <= set(st), s.replies[0])

check("five atoms: alpha, alpha again, beta, gamma, alphb, a",
      st.get("atoms") == ["05"], st.get("atoms"))
check("a repeated name is the same id (alpha 0), a same-length name is not (alphb 3),"
      " nor a prefix (a 4)", st.get("ids") == ["00", "03", "04"], st.get("ids"))

long_ = st.get("long") or []
check("a LONG is three cells", long_[:1] == ["03"], long_)
check("its two value words round-trip: 100000 = $0001:86A0",
      long_[1:3] == ["86a0", "0001"], long_)
check("the LONG cell names the first of the three (index 0)",
      long_[3:4] == ["8000"], long_)

check("deref follows a three-link chain to the atom at its end (gamma = $4002)",
      st.get("chain") == ["4002"], st.get("chain"))
check("deref leaves an unbound variable (its own cell at index 6) alone",
      st.get("unbound") == ["0006"], st.get("unbound"))

oom = st.get("oom") or []
check("the heap fills to its last cell: 4608 = $1200 cells, the bitmap's 576 x 8",
      oom[:1] == ["1200"] and int("1200", 16) == 576 * 8, oom)
check("the next allocation reports the heap full (C=1)", oom[1:2] == ["01"], oom)

s2 = Session(["selftest.", "selftest.", "halt."])
s2.run()
check("a second selftest reports the same: the run leaves nothing behind",
      s2.replies[0] == s2.replies[1], repr(s2.replies[:2]))

s3 = Session(["halt."], no_malloc=True)
text = s3.run()
check("no kMalloc block: nothing is printed, no surface is taken, the task leaves",
      text == "" and s3.exited and [c for c in s3.calls if c[0] != "syscall"] == [],
      repr(text) + " " + str(s3.calls))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
