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
* the operators: the fixed table of docs/plans/prolog.md section 2.1, including the
  comma chain, which the reader builds left-leaning;
* a syntax error reports its line and the next line still reads;
* the corpus files' clauses and queries round-trip (tests/prolog/*.pl, *.q).

Usage: python tests/py65/prolog_read.py [root]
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


def asked(lines):
    """One line per reply: the text the task printed for it, without the prompt."""
    s = Session(list(lines) + ["halt."])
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
    ("X, X", "_A, _A"),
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
    ("[a, b]", "[a, b]"),
    ("[a | T]", "[a | _A]"),
    ("[a, b | T]", "[a, b | _A]"),
    ("[a, [b, c], d]", "[a, [b, c], d]"),
    ("[a, b | [c]]", "[a, b, c]"),
    ("foo(bar(1), X)", "foo(bar(1), _A)"),
    ("'hello world'", "'hello world'"),
    ("'+'", "'+'"),
    ("a + b * c", "a+b*c"),
    ("(a + b) * c", "(a+b)*c"),
    ("a - b - c", "a-b-c"),
    ("a - (b - c)", "a-(b-c)"),
    ("a :- b, c", "a:-b, c"),
    ("a :- b, c, d", "a:-b, c, d"),
    ("a, (b, c), d", "a, (b, c), d"),
    ("a ; b ; c", "a;b;c"),
    ("\\+ a", "\\+ a"),
    ("\\+ (a, b)", "\\+ (a, b)"),
    ("a \\= b", "a\\=b"),
    ("a \\== b", "a\\==b"),
    ("1 =\\= 2", "1=\\=2"),
    ("-(3)", "- 3"),
    ("1 mod 2", "1 mod 2"),
    ("a is b", "a is b"),
]
got = asked([t + "." for t, _ in EXPECT])
for (src, want), g in zip(EXPECT, got):
    check("%-14s -> %s" % (src, want), g == want, "got %r" % g)

# --- a syntax error ---------------------------------------------------------
got = asked(["foo(.", "a.", "X = .", "[a, .", "b."])
check("a syntax error names its line",
      got[0] == "? syntax error, line 1", got[0])
check("the next line still reads", got[1] == "a", got[1])
check("a second syntax error is reported too",
      got[2] == "? syntax error, line 1" and got[3] == "? syntax error, line 1",
      got[2:4])
check("and the line after it reads", got[4] == "b", got[4])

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
