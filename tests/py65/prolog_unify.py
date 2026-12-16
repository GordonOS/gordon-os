"""py65 test of unification and the trail: plUnify, plBind, plTrailSave/plTrailUndo.

The built tasks-out/prolog.bin is booted to its prompt by tools/py65prolog.py's
Machine; the terms are read by the task's own reader and the routines are called by
their labels. What is checked:

* a variable unified with an atom is bound to it, and its cell derefs to the atom;
* f(X, b) = f(a, Y) binds both ways: X = a, Y = b -- the compound header words are
  compared and then the arguments paired;
* two different atoms do not unify, and the trail is left at its mark;
* a LONG unifies with another LONG of the same value and not with a different one:
  the two value words are compared, not just the cell;
* a compound of one arity does not unify with one of another (the header word's
  arity is part of the comparison);
* a failed unification undoes the bindings it made on the way (f(X, b) = f(a, c)
  leaves X unbound);
* undoing the trail puts a bound variable back to an unbound REF to its own cell;
* a list pattern takes a list apart: [H|T] = [1, 2, 3].

Usage: python tests/py65/prolog_unify.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Machine  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


m = Machine().boot()


def unify(text):
    """Read `A = B.` and unify its two sides: (C, the term)."""
    t = m.parse(text)
    assert t is not None, text
    hdr = t & 0x1FFF
    m.set_word("plzV", m.cell(hdr + 1))
    m.set_word("plzW", m.cell(hdr + 2))
    return m.call("plUnify"), t


def side(t, i):
    """The i-th argument (1-based) of the compound t, written."""
    return m.write(m.cell((t & 0x1FFF) + i))


def trail():
    return m.word("plzTrail")


mark = trail()
c, t = unify("X = foo.")
check("X = foo binds the variable (C=0), and X derefs to foo",
      not c and side(t, 1) == "foo" and trail() == mark + 2, (c, side(t, 1)))

c, t = unify("f(X, b) = f(a, Y).")
check("f(X, b) = f(a, Y): C=0, the left side reads f(a, b)",
      not c and side(t, 1) == "f(a, b)" and side(t, 2) == "f(a, b)",
      (c, side(t, 1), side(t, 2)))

mark = trail()
c, t = unify("a = b.")
check("a and b do not unify: C=1", c)
check("... and the failed unification leaves the trail at its mark", trail() == mark)

c, t = unify("100000 = 100000.")
check("a LONG unifies with another LONG of the same value (100000)", not c)
c, t = unify("100000 = 100001.")
check("... and not with 100001", c)

c, t = unify("f(a) = f(a, b).")
check("f(a) and f(a, b) do not unify: C=1 (the arity is in the header word)", c)

mark = trail()
c, t = unify("f(X, b) = f(a, c).")
check("f(X, b) = f(a, c) fails, and the binding of X it made is undone",
      c and trail() == mark and side(t, 1) == "f(_A, b)", (c, side(t, 1)))

c, t = unify("[H|T] = [1, 2, 3].")
check("[H|T] = [1, 2, 3] takes the list apart: the left side reads [1, 2, 3]",
      not c and side(t, 1) == "[1, 2, 3]", (c, side(t, 1)))

v = m.parse("X.")
foo = m.parse("foo.")
m.call("plTrailSave")
saved = m.word("plzV")
m.set_word("plzV", v)
m.set_word("plzW", foo)
m.call("plUnify")
bound = m.deref(v)
m.set_word("plzV", saved)
m.call("plTrailUndo")
check("the trail undo puts a bound variable back: an unbound REF to its own cell",
      bound != v and m.deref(v) == v and m.cell(v & 0x1FFF) == v and trail() == saved,
      (hex(bound), hex(m.deref(v))))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
