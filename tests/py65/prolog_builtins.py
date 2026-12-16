"""py65 test of the prolog built-ins that are not arithmetic (S7), at the console of the
built tasks-out/prolog.bin (tools/py65prolog.py serves the kernel API).

Each line is a query typed at the prompt and the line the interpreter answers with, in the
corpus's format. What is checked, both directions where a built-in has two:

* control: once/1 commits, \\+ binds nothing;
* the type tests, is_list/1;
* standard order: ==, \\==, compare/3 across kinds (variables < numbers < atoms <
  compounds; numbers by value; atoms by name; compounds by arity, name, arguments), and
  \\= leaving no binding behind;
* @<, @>, @=< and @>= agree with compare/3 across every kind of term, read and write back
  as operators (a @< b is '@<'(a, b)), and order '@' and the braces as ASCII does;
* term construction: functor/3, arg/3, =../2 (each way), copy_term/2 (fresh, shared
  variables kept shared), term_variables/2;
* findall/3 over a backtracking goal, and with no solution;
* bagof/3 once per binding of a free variable, ^ collecting everything into one bag;
  setof/3 sorted and without duplicates; both fail when the goal has no solution;
* sort/2 (duplicates go), msort/2 (they stay), keysort/2 (stable: equal keys keep their
  order), across every kind of term;
* write/1, writeq/1, print/1, nl/0, tab/1 -- the answer starts on its own line;
* the answer names the bound variables in the order the query names them, in writeq
  form (the corpus's: a conjunction is written as writeq writes it, without parens);
* clause/2 and retract/1 backtrack over the clauses; retractall/1 and abolish/1.

Usage: python tests/py65/prolog_builtins.py [root]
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


def session(pairs, setup=()):
    """Type `setup` lines, then each query; check each answer line."""
    lines = list(setup) + [q for q, _ in pairs] + ["halt.", "halt."]
    s = Session(lines)
    s.run()
    got = [r.strip("\n") for r in s.replies[len(setup):len(setup) + len(pairs)]]
    for (q, want), g in zip(pairs, got):
        check("%-44s %s" % (q, want), g == want, "got %r" % g)


MEMBER = ["assert(member(X, [X|_])).", "assert((member(X, [_|T]) :- member(X, T)))."]

session([
    ("once(member(X, [a,b])).", "X = a."),
    ("\\+ member(z, [a]).", "true."),
    ("\\+ X = 1.", "false."),
    ("(\\+ \\+ X = 1), var(X).", "true."),
], MEMBER)

session([
    ("var(X).", "true."), ("var(a).", "false."), ("nonvar(f(X)).", "true."),
    ("atom(a).", "true."), ("atom([]).", "true."), ("atom(1).", "false."),
    ("atom(f(a)).", "false."), ("integer(-7).", "true."), ("integer(100000).", "true."),
    ("number(a).", "false."), ("atomic(1).", "true."), ("atomic(f(a)).", "false."),
    ("compound(f(a)).", "true."), ("compound([a]).", "true."), ("compound(a).", "false."),
    ("callable(a).", "true."), ("callable(f(X)).", "true."), ("callable(3).", "false."),
    ("is_list([1,2]).", "true."), ("is_list([]).", "true."),
    ("is_list([1|T]).", "false."), ("is_list(a).", "false."),
])

session([
    ("a == a.", "true."), ("f(X) == f(X).", "true."), ("X == Y.", "false."),
    ("X \\== Y.", "true."), ("f(a) \\== f(a).", "false."),
    ("compare(O, X, 1).", "O = '<'."), ("compare(O, 1, a).", "O = '<'."),
    ("compare(O, a, f(a)).", "O = '<'."), ("compare(O, -5, 3).", "O = '<'."),
    ("compare(O, 100000, 99).", "O = '>'."), ("compare(O, abc, abd).", "O = '<'."),
    ("compare(O, 'B', a).", "O = '<'."), ("compare(O, g(a), f(a,b)).", "O = '<'."),
    ("compare(O, f(b), f(a,a)).", "O = '<'."), ("compare(O, f(a,c), f(a,b)).", "O = '>'."),
    ("compare(O, f(a), f(a)).", "O = '='."),
    ("a \\= b.", "true."), ("f(X) \\= f(1).", "false."),
    ("f(X, 1) \\= f(2, 2), var(X).", "true."),
])

# the standard order's operators: each agrees with compare/3
STD = [("X", "1"), ("1", "a"), ("a", "f(a)"), ("-5", "3"), ("abc", "abd"),
       ("g(a)", "f(a,b)"), ("f(a,c)", "f(a,b)"), ("f(a)", "f(a)")]
pairs = []
for a, b in STD:
    lt = STD.index((a, b)) < 6       # the first six are ordered a before b
    eq = a == b
    pairs += [("%s @< %s." % (a, b), "true." if lt else "false."),
              ("%s @> %s." % (a, b), "true." if not lt and not eq else "false."),
              ("%s @=< %s." % (a, b), "true." if lt or eq else "false."),
              ("%s @>= %s." % (a, b), "true." if not lt else "false.")]
session(pairs)
session([
    ("X = (a @< b), X =.. L.", "X = a@<b, L = ['@<',a,b]."),
    ("X = '@>='(1, 2).", "X = 1@>=2."),
    ("msort(['@', a, '{', '}', 'Z', '_'], L).", "L = ['@','Z','_',a,'{','}']."),
    ("X @< Y, X == Y.", "false."),
])

session([
    ("functor(f(a,b), N, A).", "N = f, A = 2."),
    ("functor(foo, N, A).", "N = foo, A = 0."),
    ("functor(7, N, A).", "N = 7, A = 0."),
    ("functor(T, g, 2), T = g(1, 2).", "T = g(1,2)."),
    ("functor(T, foo, 0).", "T = foo."),
    ("arg(2, f(a,b,c), X).", "X = b."), ("arg(4, f(a,b,c), X).", "false."),
    ("f(a,b) =.. L.", "L = [f,a,b]."), ("a =.. L.", "L = [a]."),
    ("T =.. [g, 1, 2].", "T = g(1,2)."), ("T =.. [foo].", "T = foo."),
    ("copy_term(f(X, Y, X), C), C = f(1, 2, Z).", "C = f(1,2,1), Z = 1."),
    ("copy_term(f(X), C), C = f(1), var(X).", "C = f(1)."),
    ("term_variables(f(X, g(Y, X), Z), Vs), Vs = [A, B, C], A == X, B == Y, C == Z.",
     "Vs = [_A,_B,_C]."),
])

session([
    ("findall(X, (X = 1 ; X = 2 ; X = 3), L).", "L = [1,2,3]."),
    ("findall(X-Y, (member(X, [1,2]), member(Y, [a,b])), L).", "L = [1-a,1-b,2-a,2-b]."),
    ("findall(X, fail, L).", "L = []."),
    ("findall(X, member(X, [c,a]), L), X = z.", "X = z, L = [c,a]."),
], MEMBER)

AGE = ["assert(age(peter, 7)).", "assert(age(ann, 11)).", "assert(age(pat, 8)).",
       "assert(age(tom, 5)).", "assert(age(mike, 11))."]
session([
    ("bagof(N, age(N, A), L).", "A = 5, L = [tom]."),
    ("bagof(N, age(N, 11), L).", "L = [ann,mike]."),
    ("bagof(N, A^age(N, A), L).", "L = [peter,ann,pat,tom,mike]."),
    ("setof(N, A^age(N, A), L).", "L = [ann,mike,pat,peter,tom]."),
    ("setof(A-N, age(N, A), L).", "L = [5-tom,7-peter,8-pat,11-ann,11-mike]."),
    ("setof(X, member(X, [c,a,b,a]), L).", "L = [a,b,c]."),
    ("bagof(X, member(X, [c,a,b,a]), L).", "L = [c,a,b,a]."),
    ("setof(X, fail, L).", "false."), ("bagof(X, member(X, []), L).", "false."),
    ("findall(A-L, bagof(N, age(N, A), L), R).",
     "R = [5-[tom],7-[peter],8-[pat],11-[ann,mike]]."),
], AGE + MEMBER)

session([
    ("sort([c,a,b,a], L).", "L = [a,b,c]."), ("msort([c,a,b,a], L).", "L = [a,a,b,c]."),
    ("sort([3, f(a), a, X, 2, a, 3], L), L = [V|_], V == X.", "L = [_A,2,3,a,f(a)]."),
    ("msort([b-2, a-9, 10, -3, 'B', [], [a]], L).", "L = [-3,10,'B',[],a-9,b-2,[a]]."),
    ("keysort([b-1, a-2, b-0, a-1], L).", "L = [a-2,a-1,b-1,b-0]."),
    ("sort([], L).", "L = []."), ("keysort([a], L).", "? bad argument"),
])

session([
    ("write(f('A', b)), nl.", "f(A,b)\ntrue."),
    ("writeq(f('A', 'b c', [1,2])).", "f('A','b c',[1,2])\ntrue."),
    ("print(x).", "x\ntrue."),
    ("tab(3), write(x).", "   x\ntrue."),
])


session([
    ("findall(X, clause(p(X), true), L).", "L = [1,2,3]."),
    ("clause(r(X), B).", "X = a, B = p(a),true."),
    ("findall(X, retract(p(X)), L).", "L = [1,2,3]."),
    ("findall(X, p(X), L).", "L = []."),
    ("retract(r(a)).", "false."),
    ("retract((r(a) :- B)).", "B = p(a),true."),
    ("retractall(q(_)), findall(X, q(X), L).", "L = []."),
    ("abolish(q(_)).", "true."),
    ("q(1).", "? unknown predicate q/1"),
], ["assert(p(1)).", "assert(p(2)).", "assert(p(3)).", "assert((r(a) :- p(a), true)).",
    "assert(q(1)).", "assert(q(2))."])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
