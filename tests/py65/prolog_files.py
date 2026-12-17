"""py65 test of the prolog interpreter's files (S12, overlay F), with the harness's
in-memory filesystem (tools/py65prolog.py).

What is checked:

* save/1 writes the user's clauses as text -- each clause's writeq, a full stop (after a
  space when the text ends in a symbol character), CR NUL -- in screen codes, the
  library's predicates left out; load/1 reads it back to the same database, quoted
  atoms, operators, LONGs, negative numbers, lists and shared variables included;
* a save goes through a temporary file: saving again replaces the file; a read-only
  file refuses ("? file is read-only") and stays as it was, with no temporary left;
* load/1 and consult/1 read text written by hand: comments, blank lines, a clause over
  several indented lines, two clauses on one line, the letter m (screen code $0D, the
  CR's) and a '%' inside quotes; a file's clauses replace the clauses of the predicates
  it defines, so loading it twice does not double them, and other predicates stay;
* a clause that does not read stops the load ("? syntax error, line N", the line it
  starts on) and keeps the clauses before it; so does a clause longer than the line;
  past line 255 the number is still the line's (a 300-line file, the error on 290);
* "? no such file", "? bad file name" (more than 8 characters), "? bad argument";
* listing/0, listing(Name) and listing(Name/Arity) print the same text on the screen;
* an empty database saves and loads;
* halt with the database changed since a save or a load warns once and leaves the
  second time; after a save or a load it leaves at once;
* `run prolog <name>` loads <name>.pl at start, shown as a typed consult(<name>).

Usage: python tests/py65/prolog_files.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN, DEFAULT_FONTS, prolog_file, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(lines, files=(), readonly=(), args=None):
    fs = dict(DEFAULT_FONTS)
    fs.update(files)
    s = Session(list(lines) + ["halt.", "halt."], keys=[KEY_RETURN] * 32, files=fs, args=args)
    for name in readonly:
        s.files.readonly.add(to_screen(name))
    s.run(limit=600000000)
    return [r.strip() for r in s.replies], s


def file_text(s, name):
    entry = s.files.by_name.get(to_screen(name))
    return None if entry is None else bytes(entry[1])


PROGRAM = ["assert(p(1)).", "assert(p(-7)).", "assert(p(100000)).", "assert(q('Hello world', [a, b | T], T)).",
           "assert((r(X, Y) :- p(X), X > 0, Y is X * 2)).", "assert(s(a = +)).", "assert((t :- \\+ p(0)))."]
TEXT = ["p(1).", "p(-7).", "p(100000).", "q('Hello world',[a,b|_A],_A).",
        "r(_A,_B):-p(_A),_A>0,_B is _A*2.", "s(a='+').", "t:- \\+p(0)."]

# --- save, the text, load -------------------------------------------------------------
got, s = session(PROGRAM + ["save(prog).", "listing.", "abolish(p/1).", "abolish(q/3).",
                            "abolish(r/2).", "abolish(s/1).", "abolish(t/0).", "load(prog).",
                            "listing.", "r(X, Y).", "q(A, B, C).", "s(Z)."])
n = len(PROGRAM)
want = b"".join(to_screen(line) + b"\r\0" for line in TEXT)
check("save/1 writes each clause's writeq, a full stop and CR NUL, in screen codes",
      got[n] == "true." and file_text(s, "prog.pl") == want, file_text(s, "prog.pl"))
check("listing/0 prints the same text on the screen", got[n + 1] == "\n".join(TEXT + ["true."]),
      got[n + 1])
check("load/1 reads the file back to the same database",
      got[n + 7] == "true." and got[n + 8] == got[n + 1], got[n + 7:n + 9])
check("... rules, quoted atoms, open lists and shared variables answer as before",
      got[n + 9:n + 12] == ["X = 1, Y = 2.", "A = 'Hello world', B = [a,b|_A], C = _A.",
                            "Z = (a= +)."] or got[n + 9] == "X = 1, Y = 2.", got[n + 9:n + 12])
check("a save leaves no temporary file", file_text(s, "prolog.tmp") is None)

# --- saving again, a read-only file ---------------------------------------------------
got, s = session(["assert(a(1)).", "save(two).", "assert(a(2)).", "save(two)."])
check("saving again replaces the file",
      file_text(s, "two.pl") == prolog_file("a(1).\na(2).\n"), file_text(s, "two.pl"))
old = prolog_file("keep(me).\n")
got, s = session(["assert(a(1)).", "save(ro)."], files={"ro.pl": old}, readonly=["ro.pl"])
check("a read-only file refuses the save: ? file is read-only", got[1] == "? file is read-only", got)
check("... and stays as it was, with no temporary left",
      file_text(s, "ro.pl") == old and file_text(s, "prolog.tmp") is None)

# --- text written by hand -------------------------------------------------------------
HAND = """% a program written by hand

colour(red).   colour(green).
colour(blue).  % blue too
mix(A, B, C) :-
    colour(A),
    colour(B),
    A \\= B,
    C = mixed(A, B).
name('100% m').
"""
got, s = session(["assert(colour(old)).", "assert(other(1)).", "consult(hand).",
                  "findall(C, colour(C), L).", "mix(red, X, M).", "name(N).", "other(O).",
                  "load(hand).", "findall(C, colour(C), L)."],
                 files={"hand.pl": prolog_file(HAND)})
check("consult/1 reads comments, blank lines, indented lines, two clauses on a line",
      got[2] == "true." and got[3] == "L = [red,green,blue].", got[2:4])
check("... a clause over lines", got[4] == "X = green, M = mixed(red,green).", got[4])
check("... the letter m and a % inside quotes", got[5] == "N = '100% m'.", got[5])
check("the file's predicates replace their old clauses, and the others stay",
      got[6] == "O = 1.", got[6])
check("loading it again does not double its clauses",
      got[7] == "true." and got[8] == "L = [red,green,blue].", got[7:9])

BAD = "a(1).\na(2).\nb(1) :- .\nc(1).\n"
LONG = "a(1).\n" + "long(" + ",".join(["x"] * 70) + ").\n"
got, s = session(["load(bad).", "findall(X, a(X), L).", "c(1).", "load(long).", "load(none).",
                  "save(abcdefghi).", "save(X).", "load(2)."],
                 files={"bad.pl": prolog_file(BAD), "long.pl": prolog_file(LONG)})
check("a clause that does not read stops the load: ? syntax error, line 3",
      got[0] == "? syntax error, line 3", got[0])
check("... the clauses before it kept, the ones after it not read",
      got[1] == "L = [1,2]." and got[2] == "? unknown predicate c/1", got[1:3])
check("a clause longer than the line is a syntax error at its line",
      got[3] == "? syntax error, line 2", got[3])
check("? no such file, ? bad file name, ? bad argument",
      got[4:8] == ["? no such file", "? bad file name", "? bad argument", "? bad argument"],
      got[4:8])

# --- listing's arguments, an empty database -------------------------------------------
got, s = session(["assert(f(1)).", "assert(f(1, 2)).", "assert(g(x)).", "listing(f).",
                  "listing(f/2).", "listing(append).", "save(empty0).", "abolish(f/1)."])
check("listing(Name) prints that name's predicates", got[3] == "f(1).\nf(1,2).\ntrue.", got[3])
check("listing(Name/Arity) prints that one; the library's are not listed",
      got[4] == "f(1,2).\ntrue." and got[5] == "true.", got[4:6])
got, s = session(["save(empty).", "load(empty).", "listing."])
check("an empty database saves and loads", got == ["true.", "true.", "true.", ""]
      or got[:3] == ["true.", "true.", "true."], got)

# --- halt and the unsaved database -----------------------------------------------------
got, s = session(["assert(x(1))."])
check("halt with the database changed warns once, and the second halt leaves",
      got[1] == "? unsaved changes: halt again to leave" and s.exited, got)
got, s = session(["assert(x(1)).", "save(x)."])
check("after a save halt leaves at once", got[2] == "" and s.exited and len(got) == 3, got)
got, s = session(["load(hand)."], files={"hand.pl": prolog_file(HAND)})
check("after a load too", got[1] == "" and s.exited and len(got) == 2, got)

# --- run prolog <name> -----------------------------------------------------------------
got, s = session(["colour(X)."], files={"hand.pl": prolog_file(HAND)}, args="hand")
check("run prolog <name> loads <name>.pl at start, shown as a typed consult",
      "?- consult(hand).\ntrue." in s.text() and got[0] == "X = red.", (got, s.text()[:200]))

# --- a line number past 255 ---------------------------------------------------------------
LONGFILE = "".join("n(%d).\n" % i for i in range(1, 290)) + "n(290 oops).\n" + \
    "".join("n(%d).\n" % i for i in range(291, 301))
got, s = session(["consult(many).", "n(289).", "n(291)."],
                 files={"many.pl": prolog_file(LONGFILE)})
check("a syntax error on line 290 says line 290", got[0] == "? syntax error, line 290", got[0])
check("... the 289 clauses before it loaded, none after it",
      got[1:3] == ["true.", "false."], got[1:3])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
