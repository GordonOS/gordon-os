"""py65 test of the prolog task's clause database: assert/asserta, clause/2, retract,
retractall and abolish.

The built tasks-out/prolog.bin is booted to its prompt by tools/py65prolog.py's
Machine; every term is read by the task's own reader and the database routines are
called by their labels (plDbAssert, plDbAsserta, plDbAbolish), and clause/2, retract/1
and retractall/1 asked as queries through the solver (plSolve): they are its clause
walk and the prelude's. What is checked:

* assertz appends and asserta prepends: p(a), p(b), then asserta p(z) is three
  clauses and clause(p(X), B) answers the asserta'd one first;
* clause/2 unifies the head and the body: the fact p(z) answers B = true;
* retract(p(b)) removes the clause once: the second call finds nothing;
* retract by head and body removes only the rule whose body also unifies, and leaves
  the fact with the same head alone;
* retractall(Head) removes every clause of the predicate and binds nothing;
* abolish(Head) drops the predicate: the count, retract and clause calls all fail;
* a number and an unbound variable are not clauses: assert refuses both;
* abolish takes the record out of its bucket chain: a predicate that hashes to the same
  bucket then takes the freed record, and both lookups still end;
* retract(Head) is retract((Head :- true)): it removes a fact, never a rule;
* assert stores a copy: binding the caller's variable afterwards leaves the stored
  clause alone, and what the clause built is kept when a console line gives the
  heap back;
* the renamer copies a term exactly, its variables fresh: a compound or a number after
  a variable, a variable after a compound, shared variables, lists and LONGs;
* a clause of 17 variables matches; one with more than the copy's map holds is refused
  with "too many variables", never stored and never a quiet no-match.

Usage: python tests/py65/prolog_db.py [root]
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


def solve(query):
    """Solve `query` (its first solution): (True, the query term) or (False, None)."""
    q = m.parse(query)
    assert q is not None, query
    m.set_word("plzV", q)
    bad = m.call("plSolve", limit=20000000)
    m.call("plTrailAll")
    return (not bad, q)


def op(label, text):
    """A database operation on the term `text`: its C (True = refused / no match).
    plDbAssert, plDbAsserta and plDbAbolish by label; retract and retractall as queries."""
    if label in ("plDbRetract", "plDbRetractAll"):
        name = "retract" if label == "plDbRetract" else "retractall"
        ok, _ = solve("%s((%s))." % (name, text.rstrip(".")))
        return not ok
    v = m.parse(text)
    assert v is not None, text
    m.set_word("plzV", v)
    return m.call(label)


def count(text):
    """The clause count of the predicate of `text`, or None when it does not exist."""
    v = m.parse(text)
    m.set_word("plzV", v)
    m.call("plSetKey")
    if m.call("plDbLookup", a=m.byte("PL_S_FID"), x=m.byte("PL_S_FAR")):
        return None
    ok, q = solve("findall(x, clause(%s, _), L)." % text.rstrip("."))
    return m.write(m.cell((q & 0x1FFF) + 3)).count("x")


def clause(head, body="B."):
    """clause(Head, Body): None when nothing matches, else (Head, Body) written."""
    ok, q = solve("clause(%s, %s)." % (head.rstrip("."), body.rstrip(".")))
    if not ok:
        return None
    return m.write(m.cell((q & 0x1FFF) + 1)), m.write(m.cell((q & 0x1FFF) + 2))


c = [op("plDbAssert", "p(a)."), op("plDbAssert", "p(b)."), op("plDbAsserta", "p(z).")]
check("assertz p(a), p(b) and asserta p(z): three clauses",
      c == [False] * 3 and count("p(_).") == 3, (c, count("p(_).")))
check("clause(p(X), B) answers the asserta'd clause first: p(z), B = true",
      clause("p(X).") == ("p(z)", "true"), clause("p(X)."))
check("retract(p(b)) removes the clause once: C=0, then C=1, and two are left",
      [op("plDbRetract", "p(b)."), op("plDbRetract", "p(b).")] == [False, True]
      and count("p(_).") == 2)

op("plDbAssert", "r(a) :- p(a).")
op("plDbAssert", "r(a).")
check("a rule r(a) :- p(a) and a fact r(a) are two clauses", count("r(_).") == 2)
check("retract by head and body: the wrong body does not match (C=1)",
      op("plDbRetract", "r(a) :- p(b)."))
check("... and the matching rule is removed (C=0), leaving one clause",
      not op("plDbRetract", "r(a) :- p(a).") and count("r(_).") == 1)
check("clause(r(X), B) on the fact that is left: r(a), B = true",
      clause("r(X).") == ("r(a)", "true"), clause("r(X)."))
check("retractall(r(_)) leaves the predicate empty (C=0, count 0)",
      not op("plDbRetractAll", "r(_).") and count("r(_).") == 0)
check("abolish(p(_)) succeeds, and the predicate is gone (its count fails)",
      not op("plDbAbolish", "p(_).") and count("p(_).") is None)
check("assert(1) and assert(X) are refused (C=1 each)",
      op("plDbAssert", "1.") and op("plDbAssert", "X."))
check("after the abolish, retract(p(a)) and clause(p(X), B) both fail",
      op("plDbRetract", "p(a).") and clause("p(X).") is None)

# --- abolish, then a predicate in the same bucket ----------------------------
m = Machine().boot()
op("plDbAssert", "p(a).")
p_id = m.atom("p")
while m.byte("PL_S_ATOMCOUNT") < p_id + 32:      # the next atom hashes with p/1
    m.atom("j%d" % m.byte("PL_S_ATOMCOUNT"))
m.atom("k0")
op("plDbAbolish", "p(_).")
op("plDbAssert", "k0(a).")
check("after abolish(p(_)), k0/1 (same bucket) takes the freed record: k0 has one"
      " clause and p is gone", count("k0(_).") == 1 and count("p(_).") is None,
      (count("k0(_)."), count("p(_).")))

# --- retract(Head) removes facts only -----------------------------------------
m = Machine().boot()
op("plDbAssert", "r(a) :- p(a).")
check("retract(r(a)) leaves the rule r(a) :- p(a) alone (C=1, still one clause)",
      op("plDbRetract", "r(a).") and count("r(_).") == 1)
op("plDbAssert", "r(a).")
check("... and removes the fact r(a)", not op("plDbRetract", "r(a).") and count("r(_).") == 1)

# --- assert stores a copy ------------------------------------------------------
m = Machine().boot()
v = m.parse("q(X).")
m.set_word("plzV", v)
m.call("plDbAssert")
keep_ok = m.word("plzHeapTop") == m.word("PL_S_DBSTART")
x = m.cell((v & 0x1FFF) + 1)
zz = m.parse("zz.")
m.set_word("plzV", x)
m.set_word("plzW", zz)
m.call("plUnify")
check("binding X after assert(q(X)) leaves the stored clause q(_)",
      clause("q(Y).") == ("q(_A)", "true"), clause("q(Y)."))
check("after the assert the heap is where the assert found it: the clause is in "
      "prolog.db, and its copy's cells are given back", keep_ok)

# --- the clause order, through the last-node pointer ---------------------------
m = Machine().boot()


def drain(name):
    """retract(name(X)) until it fails: the X values, in the order they come off."""
    out = []
    while True:
        ok, q = solve("retract(%s(X))." % name)
        if not ok:
            return out
        r = m.cell((q & 0x1FFF) + 1)               # the retract's argument, name(X)
        out.append(m.write(m.cell((m.deref(r) & 0x1FFF) + 1)))


for i in (1, 2, 3):
    op("plDbAssert", "o(%d)." % i)
op("plDbRetract", "o(3).")              # the last one goes: o(2) is the last now
op("plDbAssert", "o(4).")
op("plDbAsserta", "o(0).")
op("plDbRetract", "o(1).")              # one in the middle
op("plDbAssert", "o(5).")
check("assertz after retracting the last clause, asserta, a middle retract, assertz:"
      " the order is 0 2 4 5", drain("o") == ["0", "2", "4", "5"], drain("o"))
op("plDbAsserta", "e(1).")             # asserta into an empty list, then assertz
op("plDbAssert", "e(2).")
check("asserta into an empty list, then assertz: 1 2", drain("e") == ["1", "2"])
op("plDbAssert", "e(3).")              # the list was emptied by retract: assertz again
check("an emptied list takes assertz again: 3", drain("e") == ["3"])

# --- the renamer --------------------------------------------------------------
m = Machine().boot()
for src in ["h(f(A), B)", "g(f(A), f(B), f(A), B)", "h([A, B], [x | T])",
            "h(100000, -100000, 2147483647, [4096 | T])", "h(A, A, f(A, g(B)), B)"]:
    v = m.parse(src + ".")
    m.set_word("plzV", v)
    bad = m.call("plCopyValue", limit=500000)
    copy = m.word("plzV")
    check("the copy of %s is the term again" % src,
          not bad and m.write(copy) == m.write(v) and copy != v, (m.write(copy), m.write(v)))
v = m.parse("h(A, B).")
m.set_word("plzV", v)
m.call("plCopyValue")
copy = m.word("plzV")
check("... and its variables are fresh cells, not the original's",
      m.cell((copy & 0x1FFF) + 1) != m.cell((v & 0x1FFF) + 1))

# --- the copy's limits --------------------------------------------------------
m = Machine().boot()
vs = ["V%d" % i for i in range(17)]
op("plDbAssert", "big(%s)." % ",".join(vs))
c = clause("big(%s)." % ",".join(["_"] * 17))
check("a clause of 17 variables is stored and matches", c is not None, c)
m = Machine().boot()
r = op("plDbAssert", "huge([%s])." % ",".join(["_"] * 33))   # '_' is always a fresh one
check("one of 33 variables is refused: too many variables (PL_E_VARS = 5), and the"
      " predicate has no clause", r and m.byte("PL_S_ERR") == 5 and not count("huge(_)."),
      (r, m.byte("PL_S_ERR"), count("huge(_).")))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
