"""py65 test of the prolog task's double-quoted strings, at the console and in a consulted
file, on the built tasks-out/prolog.bin.

What is checked:

* "..." reads as a string: an answer shows it quoted, write/1 prints its text, a ""
  inside it is one ", and "" is [];
* strings unify and compare by their text, as arguments, in lists and in the database;
* a ' or a % inside a string is text: the line still ends at its full stop;
* "..." =.. [_|Codes] gives the character codes, and builds a string from them;
* 63 characters read, 64 are a syntax error;
* in a file: strings with an apostrophe, a % and a /* inside them, and listing writes
  a string back so the reader reads it again.

Usage: python tests/py65/prolog_strings.py [root]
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
    'X = "hello world".',
    'write("it\'s here"), nl.',
    'X = "say ""hi""".',
    'X = "".',
    '"ab" = "ab".',
    '"ab" = "ac".',
    '"ab" == "ab".',
    'X = "50% off".',
    'member(X, ["a", "b"]), X = "b".',
    '"ab" =.. [_|L].',
    'X =.. [[], 8, 9].',
    'assert(d("forest of giants")), d(X).',
    'd("forest of giants").',
    'X = "' + "x" * 63 + '".',
    'X = "' + "x" * 64 + '".',
])
check("a string answer is quoted", got[0] == 'X = "hello world".', got[0:1])
check("write prints the text; a ' in it is text", got[1] == "it's here\ntrue.", got[1:2])
check('"" inside a string is one "', got[2] == 'X = "say ""hi""".', got[2:3])
check('"" is []', got[3] == "X = [].", got[3:4])
check("strings unify by their text", got[4:6] == ["true.", "false."], got[4:6])
check("== compares them", got[6] == "true.", got[6:7])
check("a % in a string is text", got[7] == 'X = "50% off".', got[7:8])
check("member finds a string", got[8] == 'X = "b".', got[8:9])
check("=.. gives the character codes", got[9] == "L = [1,2].", got[9:10])
check("=.. builds a string from codes", got[10] == 'X = "hi".', got[10:11])
check("a string in the database", got[11] == 'X = "forest of giants".', got[11:12])
check("... and matched there", got[12] == "true.", got[12:13])
check("63 characters read", got[13] == 'X = "' + "x" * 63 + '".', got[13:14])
check("64 are a syntax error", "syntax error" in got[14], got[14:15])

# --- in a file -----------------------------------------------------------------------------
TEXT = """place("forest of giants").
place("it's dark").
place("100% sure").
place("no /* comment */ here").
say(X) :- write("you see "), write(X), nl.
"""
got, s = session(["consult(str).", "findall(X, place(X), L).",
                  'say("a lake").', "listing(say)."],
                 files={"str.pl": prolog_file(TEXT)})
check("a file with strings loads", got[0] == "true.", got[0:1])
check("... its strings all there",
      got[1] == 'L = ["forest of giants","it\'s dark","100% sure","no /* comment */ here"].',
      got[1:2])
check("a string written by a clause", got[2] == "you see a lake\ntrue.", got[2:3])
check("listing writes strings quoted",
      got[3].startswith('say(_A):-write("you see "),write(_A),nl.'), got[3:4])

print("FAILS: %d" % fails)
