"""py65 test of the prolog solver (S6): resolution, backtracking, cut and the control
constructs, on the built tasks-out/prolog.bin.

tools/py65prolog.py's Machine boots the task and calls plSolve / plSolveNext by label:
a query is read by the task's own reader, every solution is taken in turn, and each is
reported by writing the query term (its variables bound) with the task's own writer.
What is checked:

* append/3 forwards, backwards and with both inputs open (every split of a list);
* member/2 enumerates every element in order, then fails; a query with no solution
  fails;
* a cut prunes the alternatives of its own clause and not the caller's; a cut and then
  a failure fail the call (no other clause is tried); a cut in call/1 is local;
* ';' tries its left branch first; if-then-else commits to the condition's first
  solution and takes the else branch when it has none; \\+ succeeds when its goal fails
  and leaves no binding;
* nested call/1, and = inside a body;
* a call on a bound first argument leaves no choice point (the clause selection), so a
  deterministic recursion -- naive reverse of 10, a count down a 40-element list --
  ends with the choice stack and the environment stack both empty;
* a stack that does overflow, an unknown predicate and a goal that is not callable stop
  the query with their error code; a predicate with no clause left fails;
* the console answers the first solution, "true." and "false.", with the error lines.

Usage: python tests/py65/prolog_solve.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Machine, Session  # noqa: E402

PL_E_UNKNOWN, PL_E_CALL, PL_E_STACK = 7, 8, 9
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def program(m, clauses):
    for c in clauses:
        v = m.parse(c)
        assert v is not None, c
        m.set_word("plzV", v)
        assert not m.call("plDbAssert"), c


def solutions(m, query, limit=50):
    """Every solution of `query`: the query term written with its bindings, in order.
    The heap the query used is given back after it, as the console gives back a line's."""
    top = m.word("plzHeapTop")
    q = m.parse(query)
    assert q is not None, query
    m.set_word("plzV", q)
    out = []
    failed = m.call("plSolve", limit=20000000)
    while not failed and len(out) < limit:
        out.append(m.write(q))
        failed = m.call("plSolveNext", limit=20000000)
    m.call("plTrailAll")
    m.set_word("plzHeapTop", max(top, m.word("PL_S_HEAPKEEP")))
    return out


APPEND = ["app([], L, L).", "app([H|T], L, [H|R]) :- app(T, L, R)."]
MEMBER = ["mem(X, [X|_]).", "mem(X, [_|T]) :- mem(X, T)."]

m = Machine().boot()
program(m, APPEND + MEMBER)
check("append forwards: app([1,2],[3],X)",
      solutions(m, "app([1,2],[3],X).") == ["app([1,2],[3],[1,2,3])"])
check("append backwards: app(X,[3],[1,2,3])",
      solutions(m, "app(X,[3],[1,2,3]).") == ["app([1,2],[3],[1,2,3])"])
check("append with both inputs open: every split of [1,2], in order",
      solutions(m, "app(X,Y,[1,2]).") ==
      ["app([],[1,2],[1,2])", "app([1],[2],[1,2])", "app([1,2],[],[1,2])"],
      solutions(m, "app(X,Y,[1,2])."))
check("member enumerates every element in order, then fails",
      solutions(m, "mem(X,[a,b,c]).") == ["mem(a,[a,b,c])", "mem(b,[a,b,c])", "mem(c,[a,b,c])"])
check("a query with no solution fails", solutions(m, "mem(z,[a,b]).") == [])

m = Machine().boot()
program(m, ["t(1).", "t(2).", "t(3).",
            "f(X) :- t(X), !.",
            "g(X) :- t(X).",
            "h(X) :- t(X), !, X = 2.",
            "k(a) :- !, fail.", "k(b).",
            "c(X) :- call((t(X), !)).",
            "c2(X) :- t(X), call(!)."])
check("a cut prunes its own clause's alternatives: f(X) has one solution",
      solutions(m, "f(X).") == ["f(1)"])
check("... and not the caller's: g(X), f(Y) gives X = 1, 2, 3",
      solutions(m, "(g(X), f(Y)).") == ["g(1),f(1)", "g(2),f(1)", "g(3),f(1)"],
      solutions(m, "(g(X), f(Y))."))
check("a cut and then a failure: h(X) fails (t is not retried past the cut)",
      solutions(m, "h(X).") == [])
check("a cut and then fail in a clause: k(X) fails, k(b) is not tried",
      solutions(m, "k(X).") == [])
check("a cut inside call/1 is local to it: c(X) has one solution",
      solutions(m, "c(X).") == ["c(1)"])
check("call(!) cuts nothing outside: c2(X) has three",
      solutions(m, "c2(X).") == ["c2(1)", "c2(2)", "c2(3)"])

m = Machine().boot()
program(m, ["t(1).", "t(2)."])
check("';' tries its left branch first: (X = 1 ; X = 2)",
      solutions(m, "(X = 1 ; X = 2).") == ["1=1;1=2", "2=1;2=2"],
      solutions(m, "(X = 1 ; X = 2)."))
check("if-then-else commits to the condition's first solution",
      solutions(m, "(t(X) -> Y = X ; Y = 0).") == ["t(1)->1=1;1=0"],
      solutions(m, "(t(X) -> Y = X ; Y = 0)."))
check("... and takes the else branch when the condition has none",
      solutions(m, "(t(9) -> Y = 1 ; Y = 0).") == ["t(9)->0=1;0=0"])
check("if-then without an else fails when the condition does",
      solutions(m, "(t(9) -> true).") == [])
check("\\+ succeeds when its goal fails, and binds nothing",
      solutions(m, "\\+ t(9).") == ["\\+t(9)"] and solutions(m, "\\+ t(X).") == [])
check("not/1 is \\+", solutions(m, "not(t(9)).") == ["not(t(9))"])
check("nested call/1 and = in a body",
      solutions(m, "call(call((t(X), X = 2))).") == ["call(call((t(2),2=2)))"],
      solutions(m, "call(call((t(X), X = 2)))."))

# --- clause selection: a deterministic recursion leaves no choice point --------
m = Machine().boot()
program(m, ["cnt([], 0).", "cnt([_|T], s(N)) :- cnt(T, N).",
            "nrev([], []).", "nrev([H|T], R) :- nrev(T, RT), app(RT, [H], R)."] + APPEND)
lst = "[%s]" % ",".join(str(i) for i in range(10))
got = solutions(m, "nrev(%s, R)." % lst)
check("naive reverse of 10 elements: one solution, reversed",
      got == ["nrev(%s,[%s])" % (lst, ",".join(str(i) for i in reversed(range(10))))], got)


def leaves_nothing(query):
    top = m.word("plzHeapTop")
    m.set_word("plzV", m.parse(query))
    bad = m.call("plSolve", limit=20000000)
    empty = (m.word("PL_S_BTOP") == m.word("PL_S_BBASE") and
             m.word("PL_S_ETOP") == m.word("PL_S_EBASE"))
    m.call("plTrailAll")
    m.set_word("plzHeapTop", max(top, m.word("PL_S_HEAPKEEP")))
    return not bad and empty


check("... it leaves no choice point, and every environment frame is back",
      leaves_nothing("nrev(%s, R)." % lst))
check("a count down a 40-element list leaves nothing either",
      leaves_nothing("cnt([%s], N)." % ",".join(str(i % 10) for i in range(40))))

# --- errors and failures --------------------------------------------------------
m = Machine().boot()
program(m, ["d(X) :- d2(X).", "e(X) :- t(X).", "t(1).", "t2(1).", "t2(2).",
            "deep :- t2(_), deep."])


def outcome(query):
    top = m.word("plzHeapTop")
    q = m.parse(query)
    m.set_word("plzV", q)
    bad = m.call("plSolve", limit=20000000)
    m.call("plTrailAll")
    m.set_word("plzHeapTop", top)        # the console gives a line's cells back too
    return (bad, m.byte("PL_S_ERR"))


check("an unknown predicate stops the query (PL_E_UNKNOWN)",
      outcome("d(1).") == (True, PL_E_UNKNOWN))
check("a goal that is a variable or a number is not callable (PL_E_CALL)",
      outcome("X.") == (True, PL_E_CALL) and outcome("(true, 7).") == (True, PL_E_CALL))
check("a recursion that keeps a choice point at every level fills the stack (PL_E_STACK)",
      outcome("deep.") == (True, PL_E_STACK))
outcome("retract(t(1)).")
check("a predicate whose clauses are all retracted fails, without an error",
      outcome("e(X).") == (True, 0))

# --- the console ----------------------------------------------------------------
s = Session(["assert(p(a)).", "assert(p(b)).", "p(X).", "p(c).", "p(a).",
             "X = f(Y), Y = 2.", "q(1).", "halt.", "halt."])     # the first warns: unsaved
s.run()
got = [r.strip("\n") for r in s.replies[:7]]
check("the console answers the first solution, true. and false., and the errors",
      got == ["true.", "true.", "X = a.", "false.", "true.", "X = f(2), Y = 2.",
              "? unknown predicate q/1"], got)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
