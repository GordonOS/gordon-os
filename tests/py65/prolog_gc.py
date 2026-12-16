"""py65 test of the prolog collector (S10, overlay G), on the built tasks-out/prolog.bin.

What is checked:

* a deterministic countdown that needs several heaps' worth of cells runs to the end,
  and gc_stats/3 counts the collections it took;
* a term held in each kind of root survives the collections a goal after it makes: the
  current goal's environment (a clause's variable), a choice point's alternative, a
  trailed binding, findall's solutions so far, an asserted clause, and a LONG and an
  open list in a query variable;
* backtracking into a choice point made before collections still resets the heap: a
  generator whose every solution runs a countdown answers the last one;
* a deep choice-point tree that is then cut leaves garbage the next collection frees,
  and the answer is right; findall/3 over 500 solutions, which outgrows the heap while
  it collects them, completes (its solutions so far are a root);
* a goal that runs out part-way (copy_term/2 of a long list over a full heap) runs again
  after the collection and answers as in an empty heap;
* a line whose read runs out of memory is read again after one collection;
* live data bigger than the heap is "? out of memory", and the next query still runs
  the database and the library;
* called twice with nothing run between, the collector frees nothing the second time
  and leaves the heap as it was; it does not touch the atom table or the predicate
  table's keys.

Usage: python tests/py65/prolog_gc.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Machine, KEY_RETURN  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


COUNT = ["assert((count(0) :- !)).", "assert((count(N) :- N1 is N - 1, count(N1))).",
         "assert((p(X) :- X = f(a, b), count(400), X == f(a, b)))."]
LIST40 = "[" + ",".join(["1"] * 40) + "]"
QUERIES = [
    ("count(1500), gc_stats(C, _, _).", None),
    ("p(X).", "X = f(a,b)."),
    ("(X = g(1) ; X = g(2)), count(400), X == g(2).", "X = g(2)."),
    ("X = h(Y), (Y = 1 ; Y = 2), count(400), Y == 2.", "X = h(2), Y = 2."),
    ("findall(X, (between(1, 30, X), count(40)), L), length(L, N).",
     "L = [" + ",".join(str(i) for i in range(1, 31)) + "], N = 30."),
    ("assert(k(f(1, 2))), count(400), k(X).", "X = f(1,2)."),
    ("X = f(Y, 100000, [a,b|T]), count(400), Y = 1.", "X = f(1,100000,[a,b|_A]), Y = 1."),
    ("between(1, 8, X), count(300), X >= 8.", "X = 8."),
    ("once((between(1, 300, X), X >= 300)), count(400), X == 300.", "X = 300."),
    ("findall(X, between(1, 500, X), L), length(L, N), sum_list(L, S).",
     "L = [" + ",".join(str(i) for i in range(1, 501)) + "], N = 500, S = 125250."),
    ("findall(a, between(1, 400, _), L), count(150), copy_term(L, M), length(M, N).",
     "L = %s, M = %s, N = 400." % ((("[" + ",".join(["a"] * 400) + "]"),) * 2)),
    ("gc_stats(C, _, _).", None),
    ("X = " + LIST40 + ", gc_stats(C, _, _).", None),
    ("length(L, 2000).", "? out of memory"),
    ("k(X), append([a], [b], Y).", "X = f(1,2), Y = [a,b]."),
]
LINES = COUNT + [q for q, _ in QUERIES]
READ_LINE = LINES.index("X = " + LIST40 + ", gc_stats(C, _, _).")


def squeeze(m, n):
    """Before the long line is read: the heap top and the kept top 60 cells below the
    limit, the cells between them garbage, so the read runs out of room."""
    if n != READ_LINE:
        return
    lim = m.word("plzHeapLim") - 1
    top = lim - 2 * 60
    m.set_word("plzHeapTop", top)
    m.set_word("PL_S_HEAPKEEP", top)


m = Machine(keys=[KEY_RETURN] * 8, on_read=squeeze)
m.lines = LINES + ["halt.", "halt."]
m.run(limit=1500000000)
got = dict(zip(LINES, [r.strip() for r in m.replies]))

first = got[QUERIES[0][0]]
check("a countdown over several heaps' worth of cells runs to its end, collecting",
      first.startswith("C = ") and int(first[4:-1]) >= 3, first)
for q, want in QUERIES:
    if want is not None:
        check("%s -> %s" % (q, want[:60]), got[q] == want, got[q][:120])
before = int(got["gc_stats(C, _, _)."][4:-1])
after = got[LINES[READ_LINE]]
check("a line whose read ran out of memory is read again after one collection",
      after.startswith("X = " + LIST40 + ", C = ") and int(after.split("C = ")[1][:-1]) == before + 1,
      (before, after))

# the collector twice with nothing between: the second frees nothing and moves nothing
m = Machine().boot()
atoms = [m._rd(m.word("plzBlock") + i) for i in range(0, 1536, 2)]
db = m.word("plzDb")
keys = [m.mem[db + 64 + 8 * i] for i in range(56)]
m.call("plGc", a=0)
heap1 = [m._rd(m.word("plzHeapBase") + 2 * i)
         for i in range((m.word("plzHeapTop") - m.word("plzHeapBase")) // 2)]
m.call("plGc", a=0)
heap2 = [m._rd(m.word("plzHeapBase") + 2 * i)
         for i in range((m.word("plzHeapTop") - m.word("plzHeapBase")) // 2)]
check("a second collection with nothing between frees no cell",
      m.word("PL_S_GCFREED") == 0 and m.word("PL_S_GCN") == 2, m.word("PL_S_GCFREED"))
check("... and leaves every heap cell as the first left it", heap1 == heap2,
      (len(heap1), len(heap2)))
check("the collections leave the atom table as it was",
      atoms == [m._rd(m.word("plzBlock") + i) for i in range(0, 1536, 2)])
check("... and the predicate table's keys",
      keys == [m.mem[db + 64 + 8 * i] for i in range(56)])

print("FAILS:", fails)
sys.exit(1 if fails else 0)
