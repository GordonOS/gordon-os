"""py65 test of the prolog task's clause database: assert/asserta, clause/2, retract,
retractall and abolish.

The built tasks-out/prolog.bin answers the hidden `selftest.` line with hex lines
(plStDb in src/tasks/dynamic/prolog.inc), with the kernel API served by
tools/py65prolog.py. The database checks run on a fresh atom table in which the
operator names take ids 0-22, then '.' = 23, '[]' = 24, not = 25, true = 26, and the
test's own names p = 27, a = 28, b = 29, z = 30. So ATM(x) = $4000 + the id, and
ATM(z) = $401e, ATM(a) = $401c, ATM(true) = $401a.

What is checked:

* assertz appends and asserta prepends: p(a), p(b), then asserta p(z) is three
  clauses and clause(p(X), B) answers the asserta'd one first;
* clause/2 unifies the head and the body: the fact p(z) answers B = true;
* retract(p(b)) removes the clause once: the second call finds nothing;
* retract by head and body removes only the rule whose body also unifies, and leaves
  the fact with the same head alone;
* retractall(Head) removes every clause of the predicate and binds nothing;
* abolish(Head) drops the predicate: the count, retract and clause calls all fail;
* a number and an unbound variable are not clauses: assert refuses both.

Usage: python tests/py65/prolog_db.py [root]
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
names = ["db%d" % i for i in range(1, 10)]
check("the database checks were printed",
      [k for k in st if k.startswith("db")] == names, s.replies[0])

check("assertz p(a), p(b) and asserta p(z): three clauses (C=0, count 3)",
      st.get("db1") == ["00", "0003"], st.get("db1"))
check("clause(p(X), B) answers the asserta'd clause first: X = z ($401e), B = true"
      " ($401a)",
      st.get("db2") == ["00", "401e", "401a"], st.get("db2"))
check("retract(p(b)) removes the clause once: C=0, then C=1 for the second call, and"
      " two clauses are left",
      st.get("db3") == ["00", "01", "0002"], st.get("db3"))

db4 = st.get("db4") or []
check("a rule r(a) :- p(a) and a fact r(a) are two clauses", db4[:1] == ["0002"], db4)
check("retract by head and body: the wrong body does not match (C=1)",
      db4[1:2] == ["01"], db4)
check("... and the matching rule is removed (C=0), leaving one clause",
      db4[2:4] == ["00", "0001"], db4)
check("clause(r(X), B) on the fact that is left: X = a ($401c), B = true ($401a)",
      st.get("db5") == ["00", "401c", "401a"], st.get("db5"))
check("retractall(r(_)) leaves the predicate empty (C=0, count 0)",
      st.get("db6") == ["00", "0000"], st.get("db6"))
check("abolish(p(_)) succeeds, and the predicate is gone (its count fails)",
      st.get("db7") == ["00", "01"], st.get("db7"))
check("assert(1) and assert(X) are refused (C=1 each)",
      st.get("db8") == ["01", "01"], st.get("db8"))
check("after the abolish, retract(p(a)) and clause(p(X), B) both fail (C=1)",
      st.get("db9") == ["01", "01"], st.get("db9"))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
