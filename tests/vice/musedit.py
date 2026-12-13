"""musedit plays: load a tune, SPACE, and check the music runs through sid.lib --
the player's published block (SID_POS_BLOCK) moves, sid.lib is loaded, the screen
never reports 'no player' or 'no sid.lib' -- then SPACE stops it, Q quits, and the
pool is shown.

    python tests/vice/musedit.py --image temp/REU-x.bin [--tune commodo]
"""
import time

from vicetest import Session, arg_parser

p = arg_parser(__doc__, "vice-musedit.txt")
p.add_argument("--tune", default="commodo")
a = p.parse_args()
s = Session(a)
S = s.S
LIB_SID = 5
blk = S["SID_POS_BLOCK"] if "SID_POS_BLOCK" in S else S["sidPosBlock"]


def sid_lib():
    return (s.peek("libStartPage", 16)[LIB_SID], s.peek("libRefCount", 16)[LIB_SID])


def bad_text():
    t = " ".join(s.screen()).lower()
    return [w for w in ("no player", "no sid", "could not load") if w in t]


try:
    s.cmd("run musedit " + a.tune, 12)
    s.snap("musedit loaded", 25)
    s.note("focus = task %d; sid.lib start/ref before play: %s" % (s.peek("kbFocus")[0], sid_lib()))
    s.keys([" "])                                   # SPACE: play from the cursor's row
    time.sleep(2.0)
    samples = []
    for _ in range(6):
        samples.append(bytes(s.rd(blk, 8)).hex())
        time.sleep(0.5)
    s.note("SID block while playing: %s" % samples)
    s.note("SID block moves while playing: %s" % (len(set(samples)) > 3))
    s.note("sid.lib loaded while playing (start page, refs): %s" % (sid_lib(),))
    s.note("error text on screen while playing: %s" % bad_text())
    s.snap("musedit playing", 25)
    s.keys([" "])                                   # stop
    time.sleep(1.5)
    x = bytes(s.rd(blk, 8)).hex(); time.sleep(1.0); y = bytes(s.rd(blk, 8)).hex()
    s.note("SID block still after stop: %s" % (x == y))
    s.keys(["q"]); time.sleep(2)
    if "unsaved" in " ".join(s.screen()).lower():
        s.keys(["q"]); time.sleep(2)
    time.sleep(2)
    s.cmd("pool", 3)
    s.snap("pool after musedit", 10)
    s.note("task states at the end: %s" % s.task_states())

    # --- B1: the head says which half is on screen, and only a pair has one ---
    s.cmd("run musedit axelf", 12)
    pair_head = s.screen()[0]
    s.note("pair head: %r -- half marker: %s" % (pair_head, "axelf 1" in pair_head))
    s.snap("musedit on a pair", 4)
    s.keys(["q"]); time.sleep(2)
    s.cmd("run musedit commodo", 12)
    mono_head = s.screen()[0]
    s.note("mono head: %r -- no marker: %s" % (mono_head, "commodo 1" not in mono_head))
    s.keys(["q"]); time.sleep(2)
finally:
    s.close()
