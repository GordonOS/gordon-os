"""py65 test of the prolog task's keyboard input and character output: read/1,
get_char/1 and put_char/1, at the console of the built tasks-out/prolog.bin.

What is checked:

* read/1 reads a term typed at "|: ", over lines to its full stop, and unifies it;
  two reads in one query read two lines; RUN/STOP at its prompt is end_of_file;
* a read term's variables are its own: a name the query also uses is a new
  variable, and the query's answer still names the query's variables;
* a term that does not read ends the query with "? syntax error", and the next
  query answers;
* get_char/1 takes the next key without echoing it: a letter is a one-character
  atom, RETURN is end_of_line, RUN/STOP end_of_file, DEL del;
* put_char/1 prints a one-character atom, and put_char(del) rubs out the character
  before the cursor (at a row's start, the last one of the row above); anything else
  is "? bad argument".

Usage: python tests/py65/prolog_io.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN, RUN_STOP, DEFAULT_FONTS  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(lines, keys=()):
    s = Session(list(lines) + ["halt.", "halt."], keys=list(keys), files=dict(DEFAULT_FONTS))
    s.run(limit=600000000)
    return [r.strip() for r in s.replies], s


# --- read/1 ------------------------------------------------------------------------------
got, s = session(["read(X).", "foo(Y, bar).",
                  "read(A), read(B).", "a.", "[1,", "2].",
                  "X = 1, read(T).", "f(X, Z).",
                  "read(X).", RUN_STOP,
                  "read(X).", "f(.",
                  "Y = ok."])
text = s.text()
check("read/1 reads a term at its prompt", "|: " in text, text[-300:])
check("... and unifies it: X = foo(_A,bar)", "X = foo(_A,bar)." in got, got)
check("two reads read two lines, the second over two lines", "A = a, B = [1,2]." in got, got)
check("a read's variables are its own: the query's X stays 1",
      "X = 1, T = f(_A,_B)." in got, got)
check("RUN/STOP at read's prompt is end_of_file", "X = end_of_file." in got, got)
check("a term that does not read is a syntax error",
      any(g.startswith("? syntax error") for g in got), got)
check("... and the next query answers", "Y = ok." in got, got)

# --- get_char/1 and put_char/1 -----------------------------------------------------------
got, s = session(["get_char(C).", "get_char(C).", "get_char(C).", "get_char(C), get_char(D).",
                  "put_char(h), put_char(i), nl.", "put_char(ab).", "put_char(X).", "Y = ok."],
                 keys=[0x01, KEY_RETURN, 0x83, 0x86, 0x31, 0x1A])
check("get_char/1: a letter is a one-character atom", got[0] == "C = a.", got[:1])
check("... RETURN is end_of_line", got[1] == "C = end_of_line.", got[1:2])
check("... RUN/STOP is end_of_file", got[2] == "C = end_of_file.", got[2:3])
check("... a cursor key is passed over: C = '1', D = z", got[3] == "C = '1', D = z.", got[3:4])
check("get_char/1 does not echo the key", "a" not in s.text().split("get_char(C).")[1][:4],
      s.text()[:200])
check("put_char/1 prints one character", got[4] == "hi\ntrue.", got[4:5])
check("put_char/1 of a longer atom is a bad argument", got[5] == "? bad argument", got[5:6])
check("... and of a variable", got[6] == "? bad argument", got[6:7])
check("... and the next query answers", got[7] == "Y = ok.", got[7:8])

# --- DEL: get_char/1 gives del, put_char(del) rubs out -------------------------------------
got, s = session(["get_char(C).", "put_char(a), put_char(b), put_char(del), put_char(c), nl.",
                  "tab(39), put_char(x), put_char(y), put_char(del), put_char(del), put_char(z), nl.",
                  "put_char(dell)."],
                 keys=[0x80])
check("get_char/1: DEL is del", got[0] == "C = del.", got[:1])
lines = [l.rstrip() for l in s.text().split("\n")]
check("put_char(del) rubs out the character before the cursor", "ac" in lines, lines)
check("... at a row's start, the last one of the row above",
      any(l.endswith("z") and len(l) == 40 for l in lines), lines)
check("... and another longer atom is still a bad argument", got[3] == "? bad argument", got[3:4])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
