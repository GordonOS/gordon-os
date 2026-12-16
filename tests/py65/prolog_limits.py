"""py65 test of the prolog interpreter's limits (S11), on the built tasks-out/prolog.bin.

Each limit is driven to its edge by a computed query, and the query after it must
answer normally on the same session -- no input leaves the prompt unable to answer:

* the environment stack (a recursion that is not a tail call, a call/1 recursion, a
  left-nested conjunction), the choice stack (a recursion that leaves a choice point
  a level), the trail (bindings older than a choice point): "? stack full" or
  "? trail full", inside findall/3, \\+ and an if-then-else's condition as well; a
  right-nested conjunction as long runs;
* the work lists: a left-nested arithmetic expression is "? term too deep"; a copy or a
  term_variables/2 of more variables than they hold is "? too many variables", and so
  is assert/1 of such a clause;
* the heap: live data bigger than it is "? out of memory";
* the sorts take lists of up to 255 elements: 256 is "? bad argument", for a list
  whose tails are bound variables (length/2's) as for one findall/3 copied;
* the line buffer: a clause over lines that fills it is a syntax error;
* the atom table: names past its 255 atoms, or past its name pool, are
  "? atom table full", and the atoms it holds still read;
* the predicate table: a predicate past its records (more than 90 of the user's) is
  "? predicate table full", and the predicates it holds still run;
* the environment stack holds a recursion that is not a tail call 100 levels deep, and
  200 levels fill it.

Usage: python tests/py65/prolog_limits.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(lines):
    s = Session(list(lines) + ["halt.", "halt."], keys=[KEY_RETURN] * 64)
    s.run(limit=2000000000)
    return [r.strip() for r in s.replies[:len(lines)]], s


PROGRAM = [
    "assert((deep(N) :- N1 is N + 1, deep(N1), true)).",
    "assert(cp(_)).", "assert(cp(_)).",
    "assert((many(N) :- cp(N), N1 is N + 1, many(N1))).",
    "assert(fill([])).", "assert((fill([a|T]) :- fill(T))).",
    "assert((cl(N) :- N1 is N + 1, call(cl(N1)), true)).",
    "assert((mkr(0, true) :- !)).", "assert((mkr(N, (true, G)) :- N1 is N - 1, mkr(N1, G))).",
    "assert((mkl(0, true) :- !)).", "assert((mkl(N, (G, true)) :- N1 is N - 1, mkl(N1, G))).",
    "assert((sum(0, 0) :- !)).", "assert((sum(N, E + 1) :- N1 is N - 1, sum(N1, E))).",
]
# (query, its answer, what it shows); every one is followed by a plain query
CASES = [
    ("deep(0).", "? stack full", "a recursion that is not a tail call fills the environment stack"),
    ("cl(0).", "? stack full", "... and one through call/1"),
    ("mkl(400, G), call(G).", "? stack full", "... and a left-nested conjunction"),
    ("many(0).", "? stack full", "a choice point a level fills the choice stack"),
    ("length(L, 300), member(_, [a, b]), fill(L).", "? trail full",
     "bindings older than a choice point fill the trail"),
    ("findall(X, (X = 0, deep(X)), L).", "? stack full", "a full stack inside findall/3"),
    ("findall(X, (X = 0, many(X)), L).", "? stack full", "a full choice stack inside findall/3"),
    ("length(L, 300), member(_, [a, b]), \\+ \\+ fill(L).", "? trail full",
     "a full trail inside \\+"),
    ("( deep(0) -> X = 1 ; X = 2 ).", "? stack full", "a full stack in a condition"),
    ("sum(60, E), X is E.", "? term too deep", "a left-nested expression is too deep to evaluate"),
    ("length(L, 40), copy_term(L, M).", "? too many variables", "a copy of 40 variables"),
    ("length(L, 100), term_variables(L, V).", "? too many variables",
     "term_variables/2 of 100 variables"),
    ("length(L, 40), assert(big(L)).", "? too many variables", "assert/1 of a 40-variable clause"),
    ("length(L, 3000).", "? out of memory", "live data bigger than the heap"),
    ("length(L, 256), sort(L, M).", "? bad argument",
     "a sort of 256 elements, the list's tails bound variables"),
    ("findall(X, between(1, 256, X), L), msort(L, M).", "? bad argument",
     "... and of a list findall/3 copied"),
]
LINES = list(PROGRAM)
for q, _, _ in CASES:
    LINES += [q, "X = ok."]
LINES += ["mkr(400, G), call(G), G = (true, _), X = ok.",
          "findall(X, between(1, 255, X), L), msort(L, M), length(M, N), last(M, Z).",
          "length(L, 255), msort(L, M), length(M, N).",
          "X = [1,", "1," * 29, "1," * 29, "1", "X = ok."]
got, s = session(LINES)
at = dict()
for i, line in enumerate(LINES):
    at.setdefault(line, []).append(i)

i = len(PROGRAM)
for q, want, what in CASES:
    check("%s: %s" % (what, want), got[i] == want, got[i][:100])
    check("... and the next query answers", got[i + 1] == "X = ok.", got[i + 1][:100])
    i += 2
check("a right-nested conjunction of 400 goals runs",
      got[i].endswith(", X = ok."), got[i][-60:])
check("a sort of 255 elements runs", got[i + 1].endswith("N = 255, Z = 255."), got[i + 1][-60:])
check("... and of 255 whose tails are bound variables",
      got[i + 2].endswith("N = 255."), got[i + 2][-60:])
check("a clause over lines that fills the line buffer is a syntax error",
      got[i + 6] == "? syntax error, line 1", got[i + 3:i + 7])
check("... and the next query answers", got[i + 7] == "X = ok.", got[i + 7])

# the atom table: 20 new atoms a line until it is full, then the atoms it holds
lines = ["X = [" + ",".join("q%d_%d" % (n, j) for j in range(20)) + "]." for n in range(9)]
lines += ["X = 1.", "append([1], [2], X).", "X = q0_0."]     # no atom the table lacks
got, _ = session(lines)
full = [g for g in got[:9] if g == "? atom table full"]
check("past its 255 atoms the atom table is full: ? atom table full",
      len(full) >= 1 and got[8] == "? atom table full", got[:9])
check("... and the session goes on: a plain query, the library, an atom it holds",
      got[9:] == ["X = 1.", "X = [1,2].", "X = q0_0."], got[9:])

# the atom name pool: 15-character names fill it before the table
lines = ["X = [" + ",".join("abcdefghijk%02d%c" % (n, 97 + j) for j in range(7)) + "]."
         for n in range(12)]
lines += ["X = 1.", "X = abcdefghijk00a."]
got, _ = session(lines)
check("long names fill the name pool first: ? atom table full",
      got[11] == "? atom table full" and got[0].startswith("X = [abcdefghijk00a"), got[:12])
check("... and the session goes on", got[12:] == ["X = 1.", "X = abcdefghijk00a."], got[12:])

# the predicate table: one record a predicate, the prelude's among them
lines = ["assert(pr%d(1))." % n for n in range(130)] + ["pr0(X).", "append([a], [b], X)."]
got, _ = session(lines)
first_full = next((n for n, g in enumerate(got[:130]) if g == "? predicate table full"), None)
check("past its records the predicate table is full: ? predicate table full",
      first_full is not None and all(g == "true." for g in got[:first_full])
      and all(g == "? predicate table full" for g in got[first_full:130]), got[:130])
check("... after more than 90 of the user's predicates", (first_full or 0) > 90, first_full)
check("... and the predicates it holds still run, the library's too",
      got[130:] == ["X = 1.", "X = [a,b]."], got[130:])

# the environment stack holds a recursion that is not a tail call 100 levels deep
got, _ = session(["assert((down(0) :- !)).", "assert((down(N) :- N1 is N - 1, down(N1), true)).",
                  "down(100).", "down(200)."])
check("a recursion that is not a tail call runs 100 levels deep", got[2] == "true.", got[2:3])
check("... and 200 levels fill it", got[3] == "? stack full", got[3:4])

print("FAILS:", fails)
sys.exit(1 if fails else 0)
