"""py65 test of the prolog task's block comments (/* ... */), at the console and in a
consulted file, on the built tasks-out/prolog.bin.

What is checked:

* a block comment anywhere a space may go reads as a space: after a query's full stop,
  inside a term, before the clause;
* one over several typed lines: the console asks for the next line ("|: ") until it
  closes, and a '.' or a '%' inside it ends nothing;
* "/*" inside a quoted atom is text;
* a comment that never closes keeps the clause open, and the line that closes it ends it;
* in a file: a header comment over several lines (with a '%' and a quote in it), one
  after a clause, one inside a clause over two lines, a /* and a quote inside a '%'
  comment (both the comment's), and a quoted "/* */" left alone;
* a comment's lines take no room from the clause: six 60-character lines in a file,
  three long typed lines at the console.

Usage: python tests/py65/prolog_comments.py [root]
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


def session(lines, files=None):
    fs = dict(DEFAULT_FONTS)
    fs.update(files or {})
    s = Session(list(lines) + ["halt.", "halt."], keys=[KEY_RETURN] * 32, files=fs)
    s.run(limit=600000000)
    return [r.strip() for r in s.replies], s


# --- at the console ------------------------------------------------------------------------
got, s = session([
    "X = 1. /* after the stop */",
    "X = /* the answer */ 42.",
    "/* first */ Y = a.",
    "assert((p(X) :- /* a comment over lines.",
    "50% of it. */ X = 1)).",
    "p(Y).",
    "X = '/* quoted */'.",
    "X = 3 /* not closed",
    "closed */ .",
])
check("a comment after the full stop", got[0] == "X = 1.", got[0:1])
check("a comment inside a term", got[1] == "X = 42.", got[1:2])
check("a comment before the query", got[2] == "Y = a.", got[2:3])
check("a comment over typed lines: the clause goes on, a '.' and a '%' in it end nothing",
      got[3] == "|:" and got[4] == "true.", got[3:5])
check("... and the clause it was in runs", got[5] == "Y = 1.", got[5:6])
check("/* inside a quoted atom is text", got[6] == "X = '/* quoted */'.", got[6:7])
check("a comment that has not closed keeps the clause open", got[7] == "|:", got[7:8])
check("... and the line that closes it ends it", got[8] == "X = 3.", got[8:9])

# --- in a file -----------------------------------------------------------------------------
TEXT = """/* a header over lines,
   with a % and a 'quote */
a(1). /* after a clause */
b(2) :- /* inside, over
  two lines. */ true.
% a line comment
% a line comment with /* in it, and a ' too
c('/* no */').
"""
got, s = session(["consult(cmt).", "a(X).", "b(X).", "c(X)."], files={"cmt.pl": prolog_file(TEXT)})
check("a file with block comments loads", got[0] == "true.", got[0:1])
check("... its clauses all there", got[1:4] == ["X = 1.", "X = 2.", "X = '/* no */'."],
      got[1:4])

# --- a long comment: its lines take no room from the clause ------------------------------
LONG = "/* " + "\n".join("line %d of a comment that runs for sixty characters or so .." % i
                         for i in range(6)) + " */\nd(1).\n"
got, s = session(["consult(long).", "d(X)."], files={"long.pl": prolog_file(LONG)})
check("a file's comment of six 60-character lines loads, the clause after it too",
      got[0:2] == ["true.", "X = 1."], got[0:2])
got, s = session(["X = /* a comment typed over lines, fifty characters",
                  "and a second line of it, fifty characters or so",
                  "and a third, which closes it */ 7."])
check("a typed comment over three long lines: the clause goes on and answers",
      got[0:3] == ["|:", "|:", "X = 7."], got[0:3])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
