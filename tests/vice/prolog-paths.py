"""prolog's console end to end, for comparing two builds of prolog.tsk: `run prolog`,
the family-tree clauses typed as `assert(...)`, `ancestor(tom, X)` with `;` for every
answer, a ground query, the list library (`append/3` backwards, `reverse/2`,
`length/2`), `is/2` into a LONG, `findall/3`, `setof/3` with `^`, `msort/2` and
`sort/2`, a query over two lines (the `|:` prompt), `functor/3` and `=../2`, `write/1`
and `nl/0`; then the files: `save(fam)`, `halt.`, the shell's `type fam.pl`, `run prolog
family` loading the sample program at start (after `setfont prolog`, so `type` shows
`_` and `\` as the interpreter does), `load(fam)` and a query of it, `halt.`.

After each step the log holds the screen's last lines. The session checks nothing
itself: run it on two images and diff the logs. Any difference is a change in
behaviour, apart from timing (keys arrive while the machine runs). `--keep` leaves
VICE running at the end, for looking at the console.

    python tests/vice/prolog-paths.py --image temp/REU-base.bin --out temp/ppaths-base.txt --port 6541
    python tests/vice/prolog-paths.py --image temp/REU-test.bin --out temp/ppaths-new.txt --port 6542
    git diff --no-index temp/ppaths-base.txt temp/ppaths-new.txt
"""
import time

from vicetest import Session, arg_parser, RETURN, shots

# Keys shots.screen_code has no entry for, as the prolog font's screen codes.
EXTRA = {"[": 0x1B, "]": 0x1D, "|": 0x5D, "_": 0x60, "\\": 0xA0, "^": 0x1E}

p = arg_parser(__doc__, "vice-prolog-paths.txt")
p.add_argument("--keep", action="store_true", help="leave VICE running at the end")
a = p.parse_args()
s = Session(a)


def codes(text):
    return [EXTRA[c] if c in EXTRA else shots.screen_code(c) for c in text]


def last_line():
    rows = [l for l in s.screen() if l.strip()]
    return rows[-1] if rows else ""


def wait_prompt(limit=30):
    t0 = time.time()
    while time.time() - t0 < limit:
        if last_line().startswith("?-"):
            return True
        time.sleep(0.5)
    return False


def typed(text):
    s.keys(codes(text), gap=0.12)
    time.sleep(0.25)
    s.keys([RETURN])


def ask(text, more=0, wait=3.0):
    """Type a line, `;` for `more` further answers, then wait for the prompt (a
    RETURN ends an answer still waiting for its key)."""
    typed(text)
    time.sleep(wait)
    for _ in range(more):
        s.keys(codes(";"))
        time.sleep(wait)
    if not wait_prompt():
        s.keys([RETURN])
        wait_prompt()
    s.snap(text)


try:
    s.cmd("run prolog", wait=2)
    s.snap("started (prompt %s)" % wait_prompt(90))
    for q in ["assert(parent(tom, bob)).", "assert(parent(tom, liz)).",
              "assert(parent(bob, ann)).", "assert(parent(bob, pat)).",
              "assert(parent(pat, jim)).",
              "assert((ancestor(X, Y) :- parent(X, Y))).",
              "assert((ancestor(X, Y) :- parent(X, Z), ancestor(Z, Y))).", ]:
        ask(q, wait=2.0)
    ask("ancestor(tom, X).", more=4)
    ask("parent(tom, bob).")
    ask("append(X, Y, [1,2]).", more=2)
    ask("reverse([a,b,c], R), length(R, N).")
    ask("X is 6 * 7, Y is 100000 * 3 + 1.")
    ask("findall(X-Y, parent(X, Y), L).", wait=5)
    ask("setof(X, Y^parent(X, Y), L).", wait=8)
    ask("msort([c,a,b,a], L), sort([c,a,b,a], S).", wait=5)
    typed("between(1, 5, X),")
    time.sleep(2)
    ask("X > 2.", more=2)
    ask("functor(T, point, 3), T =.. L.", wait=4)
    ask("write('hello, '), write(world), nl.", wait=4)
    ask("save(fam).", wait=8)
    typed("halt.")
    time.sleep(4)
    s.snap("halt (saved: no warning)")
    s.cmd("setfont prolog", wait=3)      # type shows _ and \ as prolog.fnt draws them
    s.cmd("type fam.pl", wait=4)
    s.snap("type fam.pl")
    s.cmd("run prolog family", wait=2)
    s.snap("run prolog family (prompt %s)" % wait_prompt(120))
    ask("grandparent(tom, X).", more=1)
    ask("load(fam).", wait=8)
    ask("ancestor(tom, X).", more=2)
    if not a.keep:
        typed("halt.")
        time.sleep(4)
        s.snap("halt")
        s.note("task states: %s" % s.task_states())
finally:
    if a.keep:
        s.note("VICE left running")
    else:
        s.close()
