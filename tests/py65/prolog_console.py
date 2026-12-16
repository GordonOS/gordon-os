"""py65 test of the prolog console (S9), on the built tasks-out/prolog.bin with its
overlays (prolog.ovl, served by tools/py65prolog.py as overlay.lib leaves them).

What is checked:

* a query with variables answers its first solution; while choice points are left the
  console waits for a key: ';' (or 'n', or space) prints " ;" and the next answer, any
  other key ends the answer with "."; the last one then prints "false.";
* a query with no choice point left ends at once with "." -- no key is asked for;
* a query with no bindings answers "true."; a failing one "false.";
* a clause that does not end on its line goes on to the next ("|: "), in one buffer;
  a blank line or a line of only a comment reads nothing and the prompt comes back;
* a syntax error names its line and the next query answers;
* the list library (the prelude): append/3, member/2, reverse/2, nth0/3, nth1/3,
  last/2, select/3, sum_list/2, max_list/2 -- and a user's own definition of one
  replaces the library's, so its solutions are the user's only;
* halt/0 inside a query leaves the task;
* RUN/STOP at the prompt breaks off what was typed -- the lines a clause was continued
  over too -- and the next prompt reads a new line;
* each query starts with an empty trail: queries that each leave 20 bindings on it,
  more than its 256 entries together, all answer;
* the session runs through its overlays: the reader, the writer, the database, the
  built-ins and the prelude are each loaded when used.

Usage: python tests/py65/prolog_console.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN, RUN_STOP, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def replies(lines, keys=()):
    s = Session(list(lines) + ["halt.", "halt."],
                keys=[KEY_RETURN if k == "\r" else to_screen(k)[0] for k in keys])
    s.run()
    return [r.strip("\n") for r in s.replies[:-1]], s


FAMILY = ["assert(parent(tom, bob)).", "assert(parent(tom, liz)).", "assert(parent(bob, ann))."]

got, s = replies(FAMILY + ["parent(X, Y)."], keys=[";", ";"])
check("';' asks for the next answer; the last one, with no choice point left, ends '.'",
      got[3] == "X = tom, Y = bob ;\nX = tom, Y = liz ;\nX = bob, Y = ann.", got[3])
check("the session ran through its overlays: R, W, D and P each loaded",
      set(s.overlay_changes) >= {0, 1, 2, 5}, s.overlay_changes)
got, _ = replies(FAMILY + ["parent(X, Y)."], keys=["\r"])
check("a key other than ';' ends the answer with '.'", got[3] == "X = tom, Y = bob.", got[3])
got, _ = replies(FAMILY + ["parent(X, ann) ; parent(X, zed)."], keys=[";"])
check("';' after the last answer that leaves a choice point: false.",
      got[3] == "X = bob ;\nfalse.", got[3])
got, _ = replies(FAMILY + ["parent(bob, X).", "parent(ann, X)."])
check("one solution and no choice point: '.' at once, no key asked for",
      got[3] == "X = ann.", got[3])
check("a failing query: false.", got[4] == "false.", got[4])
got, _ = replies(FAMILY + ["parent(tom, liz)."], keys=["\r"])
check("a query with no bindings: true.", got[3] == "true.", got[3])
got, _ = replies(["X = 1 ; X = 2."], keys=["n"])
check("'n' asks for more", got[0] == "X = 1 ;\nX = 2.", got[0])
got, _ = replies(["X = 1 ; X = 2."], keys=[" "])
check("space asks for more too", got[0] == "X = 1 ;\nX = 2.", got[0])

#  a continued line takes the next scripted line: its reply is "|: " and the answer
s = Session(["X = f(", "a).", "Y = [1,", "2] , Z = 3.", "", "% a comment", "true.", "halt."])
s.run()
got = [r.strip("\n") for r in s.replies]
check("a query over two lines: '|: ', then the answer", got[0:2] == ["|: ", "X = f(a)."], got)
check("a list and a conjunction over two lines",
      got[2:4] == ["|: ", "Y = [1,2], Z = 3."], got)
check("a blank line and a line of only a comment read nothing; the next query answers",
      got[4:7] == ["", "", "true."], got)

got, _ = replies(["foo(.", "X = 1."])
check("a syntax error names its line, and the next query answers",
      got == ["? syntax error, line 1", "X = 1."], got)

got, _ = replies([
    "append(X, [3], [1,2,3]).", "member(b, [a,b,c]).", "reverse([1,2,3], R).",
    "nth0(1, [a,b,c], E).", "nth1(1, [a,b,c], E).", "last([a,b,c], L).",
    "select(b, [a,b,c], R).", "sum_list([1,2,3,4], S).", "max_list([3,9,2], M).",
    "findall(X, member(X, [a,b]), L).", "length(L, 2), append(L, [c], M).",
])
check("the list library", got == [
    "X = [1,2].", "true.", "R = [3,2,1].", "E = b.", "E = a.", "L = c.",
    "R = [a,c].", "S = 10.", "M = 9.", "L = [a,b].", "L = [_A,_B], M = [_A,_B,c]."], got)

got, _ = replies(["assert(member(mine, _)).", "findall(X, member(X, [a,b]), L)."])
check("a user's own member/2 replaces the library's: its solutions only",
      got[1] == "L = [mine].", got)

got, s = replies(["write(bye), nl, halt."])
check("halt/0 inside a query leaves the task", s.exited and "bye" in s.text(), s.text())

got, s = replies(["X = f(", "a,", RUN_STOP, "Y = 2.", RUN_STOP, "Z = 3."])
check("RUN/STOP breaks off a clause typed over lines; the next line is read afresh",
      got[2:] == ["", "Y = 2.", "", "Z = 3."] and s.text().count("?- ") >= 4, (got, s.text()))

VARS = "ABCDEFGHIJKLMNOPQRSU"
TRAILQ = ("T = f(%s), member(Z, [1,2]), T = f(%s)."
          % (",".join(VARS), ",".join(["1"] * len(VARS))))
got, _ = replies([TRAILQ] * 14, keys=["\r"] * 14)
check("each query starts with an empty trail: 14 queries of 20 trailed bindings answer",
      all(g.endswith(", Z = 1.") for g in got) and len(got) == 14, got[-1])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
