"""py65 test of unification and the trail: plUnify, plBind, plTrailSave/plTrailUndo.

The built tasks-out/prolog.bin answers the hidden `selftest.` line with hex lines
(plStUnify in src/tasks/dynamic/prolog.inc), with the kernel API served by
tools/py65prolog.py. The unify checks start from a fresh atom table: foo = 0, f = 1,
b = 2, a = 3, so ATM(foo) = $4000 and so on. What is checked:

* a variable unified with an atom is bound to it, and its cell derefs to the atom;
* f(X, b) = f(a, Y) binds both ways: X = a, Y = b -- the compound header words are
  compared and then the arguments paired;
* two different atoms do not unify, and the trail is left at its mark;
* a LONG unifies with another LONG of the same value and not with a different one:
  the two value words are compared, not just the cell;
* a compound of one arity does not unify with one of another (the header word's
  arity is part of the comparison);
* undoing the trail puts a bound variable back to an unbound REF to its own cell.

Usage: python tests/py65/prolog_unify.py [root]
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
    out = {}
    for line in reply.strip().splitlines():
        fields = line.split()
        if fields:
            out[fields[0]] = fields[1:]
    return out


s = Session(["selftest.", "halt."])
s.run()
st = selftest(s.replies[0])
check("the unify checks were printed",
      [k for k in ("u1", "u2", "u3", "u4", "undo", "arity") if k in st] ==
      ["u1", "u2", "u3", "u4", "undo", "arity"], s.replies[0])

check("X = foo binds the variable: C=0 and X derefs to ATM(foo) = $4000",
      st.get("u1") == ["00", "4000"], st.get("u1"))
check("f(X, b) = f(a, Y): C=0, X = a ($4003), Y = b ($4002)",
      st.get("u2") == ["00", "4003", "4002"], st.get("u2"))

u3 = st.get("u3") or []
check("a and b do not unify: C=1", u3[:1] == ["01"], u3)
check("... and the failed unification leaves the trail at its mark (no entries left)",
      u3[1:2] == ["00"], u3)

check("a LONG unifies with another LONG of the same value (100000), and not with 100001",
      st.get("u4") == ["00", "01"], st.get("u4"))

undo = st.get("undo") or []
check("the trail undo leaves the variable an unbound REF to its own cell",
      len(undo) == 2 and undo[0] == undo[1] and undo[0] != "4000", undo)

check("f(a) and f(a, b) do not unify: C=1 (the arity is in the header word)",
      st.get("arity") == ["01"], st.get("arity"))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
