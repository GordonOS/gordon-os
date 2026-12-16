"""py65 test of the prolog reader and writer (S4): screen codes to terms and back.

The built tasks-out/prolog.bin parses each line at the prompt with the reader and
writes the term back with writeq, through the kernel API served by
tools/py65prolog.py. What is checked:

* the round-trip property: every term in the list is written back in canonical form,
  and typing that canonical text again prints the same text (the writer and the
  reader agree on the canonical form);
* the canonical forms themselves: variables are named _A, _B in the order their cells
  first appear, numbers print in decimal (INT and LONG), lists print [a, b | T],
  operators print with the parens their precedence needs, a quoted atom stays quoted;
* the operators: the fixed table of docs/plans/prolog.md section 2.1, with =.. and ^;
  a ',' chain is right-leaning as standard Prolog has it (a, b, c is ','(a, ','(b, c)))
  and a negative number after a symbolic operator is written apart from it (a- -1);
* a syntax error reports its line and the next line still reads;
* the limits are errors with their message and the machine survives them: a term
  nested deeper than the task's stack can take is "term too deep" (the stack never
  goes below the floor), a term with more named variables than the table holds is
  "too many variables", and every variable before that keeps its identity;
* a list and a conjunction of any length read without depth, and a term nested deeper
  than the writer's stack is written up to it and ends in " ...";
* the heap a console line used is given back when the line is answered;
* the corpus files' clauses and queries round-trip (tests/prolog/*.pl, *.q).

Usage: python tests/py65/prolog_read.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Machine, Session, task_symbols  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def asked(lines):
    """What writeq prints for each line read as a term ("?" when it does not read): the
    task's own reader and writer, called on a fresh booted task."""
    m = Machine().boot()
    out = []
    for line in lines:
        v = m.parse(line)
        out.append("?" if v is None else m.write(v))
    return out


def console(lines):
    """One line per reply at the console: the text the task printed for it."""
    s = Session(list(lines) + ["halt.", "halt."])
    s.run()
    return [r.strip("\n") for r in s.replies[:-1]]


# --- the round-trip property ------------------------------------------------
TERMS = ["a", "X", "-5", "100000", "[a,b|T]", "foo(bar(1), X)", "a+b*c", "(a+b)*c",
         "'hello world'"]
got = asked([t + "." for t in TERMS])
canon = got
again = asked([t + "." for t in canon])
check("every term is written back in a canonical form", all(canon), got)
check("typing the canonical text again prints the same text", again == canon,
      list(zip(canon, again)))

# --- the canonical forms ----------------------------------------------------
EXPECT = [
    ("a", "a"),
    ("X", "_A"),
    ("_", "_A"),              # writeq names every unbound cell by first appearance
    ("X, X", "_A,_A"),
    ("X + Y", "_A+_B"),
    ("-5", "-5"),
    ("4095", "4095"),
    ("-4096", "-4096"),
    ("4096", "4096"),
    ("100000", "100000"),
    ("-100000", "-100000"),
    ("2147483647", "2147483647"),
    ("[]", "[]"),
    ("[a]", "[a]"),
    ("[a, b]", "[a,b]"),
    ("[a | T]", "[a|_A]"),
    ("[a, b | T]", "[a,b|_A]"),
    ("[a, [b, c], d]", "[a,[b,c],d]"),
    ("[a, b | [c]]", "[a,b,c]"),
    ("foo(bar(1), X)", "foo(bar(1),_A)"),
    ("'hello world'", "'hello world'"),
    ("'+'", "'+'"),
    ("a + b * c", "a+b*c"),
    ("(a + b) * c", "(a+b)*c"),
    ("a - b - c", "a-b-c"),
    ("a - (b - c)", "a-(b-c)"),
    ("a :- b, c", "a:-b,c"),
    ("a :- b, c, d", "a:-b,c,d"),
    ("a, (b, c), d", "a,(b,c),d"),
    ("a ; b ; c", "a;b;c"),
    ("\\+ a", "\\+a"),
    ("\\+ (a, b)", "\\+ (a,b)"),
    ("a \\= b", "a\\=b"),
    ("a \\== b", "a\\==b"),
    ("1 =\\= 2", "1=\\=2"),
    ("-(3)", "- 3"),
    ("1 mod 2", "1 mod 2"),
    ("a is b", "a is b"),
    ("X =.. [f, a]", "_A=..[f,a]"),
    ("X ^ Y ^ p(X)", "_A^_B^p(_A)"),
    ("a - (-1)", "a- -1"),
    ("a - -1", "a- -1"),
    ("a - (-100000)", "a- -100000"),
    ("1 - 2", "1-2"),
    ("f(A,B,C,D,E,F,G,H,I,I)", "f(_A,_B,_C,_D,_E,_F,_G,_H,_I,_I)"),
]
got = asked([t + "." for t, _ in EXPECT])
for (src, want), g in zip(EXPECT, got):
    check("%-14s -> %s" % (src, want), g == want, "got %r" % g)

# --- a syntax error ---------------------------------------------------------
got = console(["foo(.", "true.", "X = .", "[a, .", "true."])
check("a syntax error names its line",
      got[0] == "? syntax error, line 1", got[0])
check("the next line still reads", got[1] == "true.", got[1])
check("a second syntax error is reported too",
      got[2] == "? syntax error, line 1" and got[3] == "? syntax error, line 1",
      got[2:4])
check("and the line after it reads", got[4] == "true.", got[4])

# --- the structure: a right-leaning ',' chain -------------------------------
m = Machine().boot()
t = m.parse("(a, b, c).")
check("(a, b, c) is ','(a, ','(b, c)): the chain is right-leaning",
      m.write(m.cell((t & 0x1FFF) + 1)) == "a" and m.write(m.cell((t & 0x1FFF) + 2)) == "b,c")

# --- the limits are errors, and the machine survives them --------------------
deep = "f(" * 40 + "a" + ")" * 40 + "."
s = Session([deep, "true.", "[" * 46 + "a" + "]" * 46 + ".", "true.", "halt."])
s.run()
got = [r.strip("\n") for r in s.replies[:-1]]
check("40 nested f( is a term too deep, and the next line reads",
      got[:2] == ["? term too deep", "true."], got[:2])
check("46 nested [ is a term too deep too", got[2:4] == ["? term too deep", "true."], got[2:4])
check("the task's stack never went below the floor ($50) by more than a leaf's calls",
      s.min_sp >= 0x30, hex(s.min_sp))
m = Machine().boot()
n = 2
while m.parse("f(" * n + "a" + ")" * n + ".") is not None:
    n += 1
check("a nesting of 20 reads (the deepest is %d)" % (n - 1), n - 1 >= 20, n - 1)

names = [chr(ord("A") + i) for i in range(25)]
got = asked(["f(%s)." % ",".join(names[:24])]) + console(["f(%s)." % ",".join(names), "true."])
check("24 named variables read", got[0].count("_") == 24 and not got[0].startswith("?"), got[0])
check("a 25th is too many variables, and the next line reads",
      got[1:] == ["? too many variables", "true."], got[1:])

# --- length costs no depth ----------------------------------------------------
m = Machine().boot()
elems = [str(i % 10) for i in range(55)]
t = m.parse("[%s]." % ",".join(elems))
check("a list of 55 elements reads and writes back",
      t is not None and m.write(t) == "[%s]" % ",".join(elems))
goals = ["g%d" % i for i in range(20)]
t = m.parse("(%s)." % ",".join(goals))
check("a conjunction of 20 goals reads and writes back",
      t is not None and m.write(t) == ",".join(goals))

# --- a term deeper than the writer's stack -----------------------------------
m = Machine().boot()
f = m.atom("f")
m.call("plAllocCells", a=2 * 40 + 1)
base = m.word("plzIdx")
for i in range(40):                       # f(f(...f(a)...)), 40 deep, built cell by cell
    m.set_cell(base + 2 * i, (1 << 10) | f)
    m.set_cell(base + 2 * i + 1, 0x2000 | (base + 2 * i + 2))
m.set_cell(base + 80, 0x4000 | m.atom("a"))
out = m.write(0x2000 | base)
check("a term deeper than the writer's stack is written up to it and ends in ' ...'",
      out.startswith("f(f(f(") and out.endswith(" ...") and out.count("(") >= 30, out[-40:])

# --- a console line gives its heap back --------------------------------------
syms, _ = task_symbols(ROOT)
tops = []
s = Session(["foo(bar, [1, 2, 3], X).", "a + b * c.", "foo(bar, [1, 2, 3], X).", "halt."],
            on_read=lambda sess, i: tops.append(sess._rd(syms["plzHeapTop"])))
s.run()
check("the heap top is the same at every prompt: a line's cells are given back",
      len(set(tops)) == 1, [hex(x) for x in tops])

# --- the corpus files' lines round-trip -------------------------------------
CORPUS = os.path.join(ROOT, "tests", "prolog")
corpus_lines = []
for name in sorted(os.listdir(CORPUS)):
    if not name.endswith((".pl", ".q")):
        continue
    with open(os.path.join(CORPUS, name), encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line and not line.startswith("%"):
                corpus_lines.append(line)
first = asked([l if l.endswith(".") else l + "." for l in corpus_lines])
second = asked([f + "." for f in first])
bad = [(l, f, s) for l, f, s in zip(corpus_lines, first, second) if f != s or f.startswith("?")]
check("the corpus clauses and queries round-trip (%d lines)" % len(corpus_lines),
      not bad, bad[:2])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
