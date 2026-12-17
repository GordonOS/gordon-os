"""py65 test of the prolog task's file streams: see/1, seen/0, seeing/1, tell/1, told/0,
telling/1 and append/1, with read/1, get_char/1, write/1, writeq/1, nl/0, tab/1,
put_char/1 and listing/1 going to and coming from files, on the harness's in-memory
filesystem (tools/py65prolog.py).

What is checked:

* tell/1 sends write, writeq, nl, tab, put_char and listing to the file; told/0 makes the
  file at exactly the text's size, in screen codes with CR NUL line ends, as save/1
  writes text; the answers, the prompt and the errors stay on the screen;
* telling/1 and seeing/1 name the open file, or user; tell(user) and see(user) close;
* append/1 adds to what the file holds; tell/1 starts it afresh;
* see/1 makes read/1 read the file's terms in turn (two on one line too) and then
  end_of_file, and get_char/1 its characters, a line's end as end_of_line and the end as
  end_of_file; seen/0 gives the keyboard back;
* a missing input file is "? no such file"; told to a read-only file is "? file is
  read-only" and leaves it as it was; save, load and consult while an output file is
  open are "? an output file is open: told first", and the next query answers.

Usage: python tests/py65/prolog_streams.py [root]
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


def session(lines, files=(), readonly=()):
    fs = dict(DEFAULT_FONTS)
    fs.update(files)
    s = Session(list(lines) + ["halt.", "halt."], keys=[KEY_RETURN] * 32, files=fs)
    for name in readonly:
        s.files.readonly.add(to_screen(name))
    s.run(limit=600000000)
    return [r.strip() for r in s.replies], s


def file_bytes(s, name):
    entry = s.files.by_name.get(to_screen(name))
    return None if entry is None else bytes(entry[1])


def text(*lines):
    """Lines as a written file holds them: screen codes, each ended by CR NUL."""
    return b"".join(to_screen(line) + b"\r\0" for line in lines)


# --- output ------------------------------------------------------------------------------
got, s = session([
    "tell(out), write(hello), nl, writeq('A b'), tab(2), put_char(z), nl, told.",
    "tell(out2), telling(F), X = 1, told, telling(G).",
    "assert(p(1)), assert((p(X) :- X > 1)), tell(lst), listing(p), told.",
    "tell(app), write(one), nl, told, append(app), write(two), nl, told.",
    "tell(fresh), write(a), nl, told, tell(fresh), write(b), nl, told.",
    "tell(empty), told.",
    "tell(x1), write(q), tell(user), telling(T).",
])
check("tell/write/nl/writeq/tab/put_char/told: the file's text",
      file_bytes(s, "out") == text("hello", "'A b'  z"), file_bytes(s, "out"))
check("... and the query's answer stays on the screen", got[0] == "true.", got[:1])
check("telling/1 names the open file, and user once it is closed",
      got[1] == "F = out2, X = 1, G = user.", got[1:2])
check("listing/1 goes to the output file",
      file_bytes(s, "lst") == text("p(1).", "p(_A):-_A>1."), file_bytes(s, "lst"))
check("append/1 adds to what the file holds",
      file_bytes(s, "app") == text("one", "two"), file_bytes(s, "app"))
check("tell/1 starts the file afresh", file_bytes(s, "fresh") == text("b"), file_bytes(s, "fresh"))
check("an empty output is a file of two NULs", file_bytes(s, "empty") == b"\0\0",
      file_bytes(s, "empty"))
check("tell(user) closes the open file first", file_bytes(s, "x1") == to_screen("q")
      and got[6] == "T = user.", (file_bytes(s, "x1"), got[6:7]))
check("no temporary file is left", file_bytes(s, "prolog.tmp") is None,
      sorted(s.files.by_name)[:20])
check("the work files prolog.db and prolog.out are hidden; a file told writes is not",
      s.files.flags.get(to_screen("prolog.db")) == 0x20
      and s.files.flags.get(to_screen("prolog.out")) == 0x20
      and s.files.flags.get(to_screen("out")) == 0, dict((bytes(k), v) for k, v in s.files.flags.items()))

# --- input -------------------------------------------------------------------------------
DATA = {"data": text("f(1, 'A b').", "g([x, y]).  h(Z, Z).", "% a comment", "last."),
        "chars": text("ab", "c")}
got, s = session([
    "see(data), seeing(F), read(A), read(B), read(C), read(D), read(E), seen, seeing(G).",
    "see(chars), get_char(A), get_char(B), get_char(C), get_char(D), get_char(E), "
    "get_char(F), seen.",
    "see(nothere).",
    "X = ok.",
], files=DATA)
check("see/read: each term in turn, two on one line, then end_of_file",
      got[0] == "F = data, A = f(1,'A b'), B = g([x,y]), C = h(_A,_A), D = last, "
                "E = end_of_file, G = user.", got[0:1])
check("see/get_char: the characters, a line's end, the end",
      got[1] == "A = a, B = b, C = end_of_line, D = c, E = end_of_line, F = end_of_file.",
      got[1:2])
check("a missing input file is ? no such file", got[2] == "? no such file", got[2:3])
check("... and the next query answers", got[3] == "X = ok.", got[3:4])

# --- refusals ----------------------------------------------------------------------------
got, s = session([
    "tell(sys), write(new), nl, told.",
    "tell(w), save(prog).",
    "consult(prog).",
    "told, X = ok.",
], files={"sys": text("old")}, readonly=["sys"])
check("told to a read-only file is ? file is read-only", got[0] == "? file is read-only",
      got[0:1])
check("... and the file is as it was", file_bytes(s, "sys") == text("old"),
      file_bytes(s, "sys"))
check("save while an output file is open is refused",
      got[1] == "? an output file is open: told first", got[1:2])
check("... consult too", got[2] == "? an output file is open: told first", got[2:3])
check("... and told then closes it, the next query answering", got[3] == "X = ok.", got[3:4])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
