"""py65 test of the prolog task's grammar rules (DCG), braces and phrase/2,3.

The built tasks-out/prolog.bin is booted by tools/py65prolog.py's Session; a grammar is
consulted from a file and asserted at the console, and every answer is read off the
screen. What is checked:

* the reader takes `{T}` as '{}'(T) and `{}` as an atom; the writer prints '{}'(T)
  back as {T}, and the atoms {} and ! bare;
* a rule `H --> B` is stored as its translation: a terminal list is a unification with
  the input list, a nonterminal gets two arguments, and listing/1 shows the clause:
  [], !, a terminal list and {Goal} are checked there;
* each body form parses: terminal lists, {Goal}, \\+, ',' and ';', '->', a variable
  (phrase/3) and a nonterminal with arguments;
* phrase/2 and phrase/3 parse and generate: digits read back as numbers, a word list
  is generated, a remainder is returned, a non-sentence fails;
* a grammar consulted from a file works like one asserted at the console, and consult
  answers true.

Usage: python tests/py65/prolog_dcg.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN, DEFAULT_FONTS, prolog_file  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(pairs, setup=(), files=None):
    """Type `setup` lines, then each query; check each answer."""
    lines = list(setup) + [q for q, _ in pairs] + ["halt.", "halt."]
    fs = dict(DEFAULT_FONTS)
    fs.update(files or {})
    s = Session(lines, keys=[KEY_RETURN] * 32, files=fs)
    s.run(limit=600000000)
    got = [r.strip() for r in s.replies[len(setup):len(setup) + len(pairs)]]
    for (q, want), g in zip(pairs, got):
        check("%-46s %s" % (q, want.replace("\n", " / ")), g == want, "got %r" % g)


# --- braces in the reader and the writer ----------------------------------------------
session([
    ("X = {a, b}, X =.. L.", "X = {a,b}, L = [{},(a,b)]."),
    ("X = {}, atom(X).", "X = {}."),
    ("functor({x}, N, A).", "N = {}, A = 1."),
    ("X = f({1}, {}).", "X = f({1},{})."),
])

# --- the translation, as listing shows it -----------------------------------------------
session([
    ("assert((greeting --> [hello], name)).", "true."),
    ("listing(greeting).", "greeting(_A,_B):-_A=[hello|_C],name(_C,_B).\ntrue."),
    ("assert((e --> [])).", "true."),
    ("listing(e).", "e(_A,_B):-_A=_B.\ntrue."),
    ("assert((c --> !, [x])).", "true."),
    ("listing(c).", "c(_A,_B):-(!,_A=_C),_C=[x|_B].\ntrue."),
    ("assert((g(N) --> [N], {N > 0})).", "true."),
    ("listing(g).", "g(_A,_B,_C):-_B=[_A|_D],_A>0,_D=_C.\ntrue."),
])

# --- parsing and generating ------------------------------------------------------------
GRAMMAR = """\
digits([D|T]) --> digit(D), digits(T).
digits([D]) --> digit(D).
digit(D) --> [C], { integer(C), C >= 0, C =< 9, D = C }.
ab --> [a] ; [b].
x(N) --> ( [y] -> { N = 1 } ; { N = 2 } ).
nota --> \\+ [a], [_].
sentence --> noun, verb.
noun --> [cat].
noun --> [dog].
verb --> [runs].
any(G) --> G.
"""
FILES = {"dcg.pl": prolog_file(GRAMMAR)}
session([
    ("phrase(digits(Ds), [1,2,3]).", "Ds = [1,2,3]."),
    ("phrase(digits(Ds), [1,20]).", "false."),
    ("phrase(digits(Ds), [4,5,x], R).", "Ds = [4,5], R = [x]."),
    ("phrase(ab, [a]).", "true."),
    ("phrase(ab, [b]).", "true."),
    ("phrase(ab, [c]).", "false."),
    ("phrase(x(N), [y]).", "N = 1."),
    ("phrase(x(N), [z], R).", "N = 2, R = [z]."),
    ("phrase(nota, [b]).", "true."),
    ("phrase(nota, [a]).", "false."),
    ("findall(S, phrase(sentence, S), L).", "L = [[cat,runs],[dog,runs]]."),
    ("phrase(sentence, [cat,sleeps]).", "false."),
    ("phrase(any(noun), [dog]).", "true."),
    ("phrase([q], [q]).", "true."),
    ("phrase([q, r], L, [s]).", "L = [q,r,s]."),
], setup=["consult(dcg)."], files=FILES)

# --- consult itself: a file of grammar rules loads without an error -----------------------
session([("consult(dcg).", "true.")], files=FILES)

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
