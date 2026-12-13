"""musedit on a pair, end to end: open axelf as a pair, V to half 2, put a note in
it, save, quit, read the directory, play the two halves and watch BOTH chips move,
stop, quit -- then the same V on a mono tune, which must refuse.

    python tests/vice/musedit-pair.py --image temp/REU-x.bin [--port 6513]

The reference is a two-chip machine (a second 6581 at $DE00), so "both chips move"
is read straight off the emulator's register blocks. Exits 1 if a check fails; the
log (temp/vice-musedit-pair.txt) has the screen after every step.
"""
import time

from vicetest import Session, arg_parser

p = arg_parser(__doc__, "vice-musedit-pair.txt")
a = p.parse_args()

s = Session(a)
S = s.S
LIB_SID = 5
fails = []


def ok(what, cond):
    """Record one check. A session is a sequence of instants, so a failed check is
    reported and the run carries on: the tail of the log says what else was true."""
    s.note("%s: %s" % (what, "ok" if cond else "FAILED"))
    if not cond:
        fails.append(what)
    return cond


def head():
    return s.screen()[0]


def grid():
    """The band's lines with the cursor glyph blanked: a half switch keeps the
    cursor where it was, so the marker is not part of what changed."""
    return [r.replace(">", " ").rstrip() for r in s.screen()[1:21]]


def wait_for(word, tries=24, gap=0.15):
    said = ""
    for _ in range(tries):
        time.sleep(gap)
        said = head()
        if word in said:
            break
    return said


def chips(n=8, gap=0.3):
    """n samples of each SID's register block. The CPU is halted by the read, so one
    sample is one instant and the two chips really are compared at the same moment."""
    out = [[], []]
    for _ in range(n):
        out[0].append(s.m.mem_get(0xD400, 0x19)[1])
        out[1].append(s.m.mem_get(0xDE00, 0x19)[1])
        s.m.resume()
        time.sleep(gap)
    return out


def moved(series):
    return any(x != y for x, y in zip(series, series[1:]))


def quiet(series):
    return all(byte == 0 for sample in series for byte in sample)


def bad_text():
    t = " ".join(s.screen()).lower()
    return [w for w in ("no player", "no sid", "could not load") if w in t]


def quit_editor():
    """Q, the unsaved warning if it comes, and time for the shell to come back."""
    s.keys(["q"]); time.sleep(2.5)
    if "unsaved" in " ".join(s.screen()).lower():
        s.keys(["q"]); time.sleep(2.5)
    time.sleep(0.5)


try:
    # --- the pair is on disk before anything touches it ---
    s.cmd("dir axelf.*", 3)
    s.snap("dir axelf.* at boot", 6)
    listed = " ".join(s.screen())
    ok("both halves are in the directory", "axelf.mus" in listed and "axelf.str" in listed)

    # --- open it as a pair: the head marks the half on screen ---
    s.cmd("run musedit axelf", 12)
    s.snap("musedit on a pair", 22)
    ok("half 1 is the one on screen: %r" % head(), "axelf L" in head())
    half1 = grid()

    # --- V: half 2, and a note into it ---
    s.keys(["v"]); time.sleep(2.5)
    s.snap("half 2", 22)
    ok("half 2 is the one on screen: %r" % head(), "axelf R" in head())
    half2 = grid()
    ok("the grid is the other half's music", half2 != half1)
    s.keys([0x84]); time.sleep(0.5)                 # one row down: a note row
    s.keys(["a"]); time.sleep(0.6)                  # insert a note
    edited = grid()
    ok("the note landed on half 2", edited != half2)

    # --- SHIFT+S: one save, both halves ---
    s.keys([0x53])
    said = wait_for("saved")
    ok("the save reports itself: %r" % said, "saved" in said)
    s.snap("half 2 after the save", 22)
    quit_editor()

    # --- the save reached the filesystem, and it touched BOTH files ---
    s.cmd("dir axelf.*", 3)
    s.snap("dir axelf.* after the save", 6)
    listed = " ".join(s.screen())
    ok("the pair is still both halves after a save",
       "axelf.mus" in listed and "axelf.str" in listed)
    s.note("task states after the editor left: %s" % s.task_states())

    # --- SPACE plays 1+2: the two halves, one chip each ---
    s.cmd("run musedit axelf", 12)
    ok("re-opened on half 1: %r" % head(), "axelf L" in head())
    s.note("sid.lib start/ref before the play: %s"
           % ((s.peek("libStartPage", 16)[LIB_SID], s.peek("libRefCount", 16)[LIB_SID]),))
    s.keys([" "]); time.sleep(3.0)
    one, two = chips(8, 0.35)
    s.note("pair play: sid.lib start/ref %s"
           % ((s.peek("libStartPage", 16)[LIB_SID], s.peek("libRefCount", 16)[LIB_SID]),))
    ok("chip 1 ($D400) is playing", moved(one))
    ok("chip 2 ($DE00) is playing too", moved(two))
    ok("the two chips are playing different music: %d/8 blocks differ"
       % sum(1 for x, y in zip(one, two) if x != y),
       sum(1 for x, y in zip(one, two) if x != y) >= 6)
    ok("no error text on screen: %r" % bad_text(), not bad_text())
    ok("the player child is alive: %s" % s.task_states(), s.task_states()[3] != 0)
    s.snap("playing 1+2", 25)

    # --- SPACE stops both chips ---
    s.keys([" "]); time.sleep(1.5)
    x = bytes(s.rd(0xD400, 0x19)) + bytes(s.rd(0xDE00, 0x19))
    time.sleep(1.0)
    y = bytes(s.rd(0xD400, 0x19)) + bytes(s.rd(0xDE00, 0x19))
    ok("both chips hold still after the stop", x == y)
    quit_editor()

    # --- a mono tune has no second half, and V says so ---
    s.cmd("run musedit commodo", 12)
    s.note("mono head: %r" % head())
    s.keys(["v"])
    said = wait_for("no .str")
    ok("V on a mono tune refuses: %r" % said, "no .str" in said)
    s.snap("mono tune after V", 5)
    ok("the mono tune is still the one on screen: %r" % head(),
       "commodo" in head() and "commodo L" not in head() and "commodo R" not in head())
    quit_editor()

    # --- and a mono play leaves the second chip silent ---
    s.cmd("run musedit commodo", 12)
    s.keys([" "]); time.sleep(2.5)
    one, two = chips(6, 0.3)
    ok("mono play: chip 1 moves %s, chip 2 silent %s" % (moved(one), quiet(two)),
       moved(one) and quiet(two))
    s.keys([" "]); time.sleep(1.5)
    quit_editor()
    s.cmd("dir axelf.*", 3)
    s.snap("dir at the end", 5)
finally:
    s.close()

s.note("checks failed: %d%s" % (len(fails), "" if not fails else " -> " + "; ".join(fails)))
s.flush()
raise SystemExit(1 if fails else 0)
