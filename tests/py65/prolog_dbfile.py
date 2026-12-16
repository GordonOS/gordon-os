"""py65 test of prolog.db (S13), the clauses' store: a fixed 64 KB REU file of compiled
records, served by the harness's filesystem (tools/py65prolog.py).

What is checked:

* the prelude is in the file at start: the library answers, and the heap holds none of
  it;
* 1,500 facts and 400 rules are asserted and queried -- by first argument, the last as
  the first -- far more than the heap holds; and a query has the same heap room with
  them stored as without (a 600-element list, the most an empty database leaves room for);
* retract and abolish (Name/Arity, the standard form) over the file; clause/2 and listing read it;
* a churning program (retract, assert, repeated) fills the file and a compaction frees
  the dead records' space, with choice points open across it -- one of them standing on
  a clause retracted after its call began -- and their answers come out right (the file
  is made nearly full before each such query: the space a long run would have used);
* live clauses that fill the file are "? database full", and the session goes on;
* a filesystem with no room for prolog.db is "? no room for prolog.db" at start, and the
  task leaves.

Usage: python tests/py65/prolog_dbfile.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, Machine, KEY_RETURN, KARG, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(lines, cls=Session, near_full=()):
    """Run lines; before each line in near_full, prolog.db's free offset is moved to
    within 300 bytes of the file's end -- what a long-running program leaves -- so a
    few asserts fill it."""
    if near_full:
        m = Machine(keys=[KEY_RETURN] * 32, on_read=lambda s, i: fill_up(s, i, near_full, lines))
        m.lines = list(lines) + ["halt.", "halt."]
        m.run(limit=3000000000)
        return [r.strip() for r in m.replies[:len(lines)]], m
    s = cls(list(lines) + ["halt.", "halt."], keys=[KEY_RETURN] * 32)
    s.run(limit=3000000000)
    return [r.strip() for r in s.replies[:len(lines)]], s


def fill_up(m, i, near_full, lines):
    """The space between prolog.db's free offset and 300 bytes from its end made one
    dead record (a file is always a run of records), and the free offset moved past it."""
    if i < len(lines) and lines[i] in near_full:
        db = m.files.by_name[to_screen("prolog.db")][1]
        old = m.word("PL_S_DBFREE")
        target = 65280 - 300 - ((65280 - 300 - old) % 2)
        cells = (target - old - 10) // 2
        db[old:old + 10] = bytes([0, 0, cells & 0xFF, cells >> 8, 0, 0, 0, 0, 0, 0])
        m.set_word("PL_S_DBFREE", target)


# --- the prelude in the file -------------------------------------------------------------
m = Machine().boot()
check("the prelude is in prolog.db: the heap is empty at the first prompt",
      m.word("plzHeapTop") == m.word("plzHeapBase"),
      (m.word("plzHeapTop") - m.word("plzHeapBase")) // 2)

# --- many clauses ----------------------------------------------------------------------
PROG = ["assert((facts(0) :- !)).", "assert((facts(N) :- assert(f(N, abc)), N1 is N - 1, facts(N1))).",
        "assert((rules(0) :- !)).",
        "assert((rules(N) :- assert((g(N, X, Y) :- parent(X, Z), parent(Z, Y), X \\= Y)), "
        "N1 is N - 1, rules(N1))).",
        "assert(parent(a, b)).", "assert(parent(b, c))."]
got, s = session(PROG + ["facts(1500).", "f(1500, X).", "f(1, X).", "f(750, X).", "f(1501, X).",
                         "rules(400).", "g(400, A, B).", "g(1, A, B).",
                         "length(L, 600), length(L, N).",
                         "retract(f(750, _)).", "f(750, X).", "abolish(f/2).", "f(1, X).",
                         "clause(g(7, P, Q), B).", "listing(parent)."])
n = len(PROG)
check("1,500 facts stored", got[n] == "true.", got[n])
check("... the last, the first and the middle found by their first argument",
      got[n + 1:n + 4] == ["X = abc."] * 3, got[n + 1:n + 4])
check("... and one that is not there fails", got[n + 4] == "false.", got[n + 4])
check("400 rules stored and run", got[n + 5] == "true." and got[n + 6] == "A = a, B = c."
      and got[n + 7] == "A = a, B = c.", got[n + 5:n + 8])
check("a query's heap room with them stored: a 600-element list", got[n + 8].endswith("N = 600."),
      got[n + 8][-30:])
check("retract over the file", got[n + 9] == "true." and got[n + 10] == "false.", got[n + 9:n + 11])
check("abolish over the file", got[n + 11] == "true." and got[n + 12] == "? unknown predicate f/2",
      got[n + 11:n + 13])
check("clause/2 and listing read the file",
      got[n + 13] == "B = parent(_A,_B),parent(_B,_C),_A\\=_C." and got[n + 14] ==
      "parent(a,b).\nparent(b,c).\ntrue.", got[n + 13:n + 15])

# --- compaction --------------------------------------------------------------------------
CHURN = ["assert(c(0, x)).", "assert(p(1)).", "assert(p(2)).", "assert(p(3)).",
         "assert((churn(0) :- !)).",
         "assert((churn(N) :- retract(c(_, _)), findall(I, between(1, 40, I), L), "
         "assert(c(N, L)), N1 is N - 1, churn(N1)))."]
QS = ["churn(10), c(N, _).", "p(X), churn(10), X >= 3.",
      "p(X), (X =:= 1 -> retract(p(2)) ; true), churn(10), X >= 2.", "findall(X, p(X), L)."]
got, s = session(CHURN + QS, near_full=QS[:3])
n = len(CHURN)
check("a churning program fills prolog.db and runs on: compactions free the dead records",
      got[n] == "N = 1.", got[n])
check("... a choice point open across a compaction answers its clauses after it",
      got[n + 1] == "X = 3.", got[n + 1])
check("... one standing on a clause retracted after its call began walks on from it",
      got[n + 2] == "X = 2.", got[n + 2])
check("... and the database is what the retracts left", got[n + 3] == "L = [1,3].", got[n + 3])

# --- full of live clauses ------------------------------------------------------------------
FILL = ["assert((fill(0) :- !)).",
        "assert((fill(N) :- findall(1, between(1, 300, _), L), assert(big(N, L)), "
        "N1 is N - 1, fill(N1))).",
        "fill(100).", "X = 1.", "big(1, L), length(L, N)."]
got, s = session(FILL, near_full=["fill(100)."])
check("live clauses that fill prolog.db: ? database full", got[2] == "? database full", got[2])
check("... and the session goes on", got[3] == "X = 1.", got[3:5])


# --- no room for the file --------------------------------------------------------------
class NoRoom(Session):
    """A filesystem with no room left: kReuCreate refuses (code 1, no space)."""
    def kReuCreate(self):
        self._clobber()
        self.mem[KARG + 6] = 1
        self._cflag(1)
        self._rts()


try:
    s = NoRoom(["true."], keys=[])
    s.run(limit=50000000)
    check("no room for prolog.db: said at start, and the task leaves",
          "? no room for prolog.db" in s.text() and s.exited, s.text()[-80:])
except Exception as exc:                            # noqa: BLE001
    check("no room for prolog.db: said at start, and the task leaves", False, exc)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
