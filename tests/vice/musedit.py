"""musedit plays: load a tune, SPACE, and check the music runs through sid.lib --
the player's published block (SID_POS_BLOCK) moves, sid.lib is loaded, the screen
never reports 'no player' or 'no sid.lib' -- then SPACE stops it, Q quits, and the
pool is shown.

    python tests/vice/musedit.py --image temp/REU-x.bin [--tune commodo]
"""
import hashlib
import subprocess
import sys
import time
from pathlib import Path

from vicetest import ROOT, Session, arg_parser

p = arg_parser(__doc__, "vice-musedit.txt")
p.add_argument("--tune", default="commodo")
a = p.parse_args()
s = Session(a)
S = s.S
LIB_SID = 5
blk = S["SID_POS_BLOCK"] if "SID_POS_BLOCK" in S else S["sidPosBlock"]


def fslist(image):
    """The names in an image's filesystem. VICE writes the REU image out on exit, so a
    file musedit created or dropped is read from the session's own copy afterwards
    rather than off the running machine."""
    out = subprocess.run([sys.executable, str(ROOT / "tools" / "reufs.py"),
                          "-i", str(image), "ls"], capture_output=True, text=True)
    return [l.split()[0] for l in out.stdout.splitlines() if l.strip()]


def fshash(image, name):
    """The bytes of one file in an image, as a digest (None when it is not there)."""
    out = ROOT / "temp" / ("fs-%s-%s" % (Path(image).stem, Path(name).name))
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "reufs.py"),
                        "-i", str(image), "get", name, str(out)],
                       capture_output=True, text=True)
    if r.returncode != 0 or not out.exists():
        return None
    h = hashlib.sha256(out.read_bytes()).hexdigest()
    out.unlink()
    return h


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

    # --- B2: V trades halves, and the half on screen is the one that is saved ---
    def grid():
        """The band's lines, with the cursor glyph blanked: a half switch keeps the
        cursor where it was and only the music under it is new."""
        return [r.replace(">", " ").rstrip() for r in s.screen()[1:21]]

    s.cmd("run musedit axelf", 12)
    half1 = s.screen()[0]
    grid1 = grid()
    s.note("half 1 head: %r -- marker: %s" % (half1, "axelf 1" in half1))
    s.keys(["v"]); time.sleep(2.5)
    half2 = s.screen()[0]
    grid2 = grid()
    s.note("half 2 head: %r -- marker: %s" % (half2, "axelf 2" in half2))
    s.note("the grid is the other half's music: %s" % (grid1 != grid2))
    s.snap("musedit on half 2", 22)
    s.keys([" "]); time.sleep(2.5)                  # SPACE: the half on screen plays
    s.keys(["v"]); time.sleep(0.8)
    s.note("V is refused while the music runs: %r" % s.screen()[0])
    s.keys([" "]); time.sleep(1.5)                  # stop
    s.keys(["q"]); time.sleep(3)

    # --- B2: the half on screen is the one a save writes ---
    s.cmd("run musedit axelf", 12)
    s.keys(["v"]); time.sleep(2.5)
    s.keys([0x84]); time.sleep(0.5)                 # one row down: a note row, so the
    s.keys(["a"]); time.sleep(0.6)                  #   note lands inside the stream
    s.note("a note on half 2 changed the grid: %s" % (grid() != grid2))
    s.keys([0x53])                                  # SHIFT+S: save this half
    said = ""
    for _ in range(20):                             # the status is a second long
        time.sleep(0.15)
        said = s.screen()[0]
        if "saved" in said:
            break
    s.note("save on half 2: %r" % said)
    s.keys(["v"]); time.sleep(2.5)
    s.note("back on half 1, its grid is the one it had: %s" % (grid() == grid1))
    s.keys(["q"]); time.sleep(3)
    s.cmd("run musedit axelf", 12)
    s.keys(["v"]); time.sleep(2.5)
    s.note("half 2 after a re-open: head %r -- the saved note is there: %s" %
           (s.screen()[0], "C-4" in " ".join(s.screen())))
    s.snap("half 2 after a save and a re-open", 22)
    s.keys(["q"]); time.sleep(3)

    # --- B2: a half keeps its unsaved edits while the other one is on screen ---
    s.cmd("run musedit axelf", 12)
    top = " ".join(s.screen())
    s.note("half 1 has no C-4 before the edit: %s" % ("C-4" not in top))
    s.keys([0x84]); time.sleep(0.5)
    s.keys(["a"]); time.sleep(0.6)
    s.keys(["v"]); time.sleep(2.5)
    s.keys(["v"]); time.sleep(2.5)
    s.note("half 1's unsaved edit came back with it: %s" % ("C-4" in " ".join(s.screen())))
    s.keys(["q"]); time.sleep(2)                    # the unsaved warning
    s.keys(["q"]); time.sleep(3)                    # discard and leave

    # --- B3: a save writes both halves, and a quit warns about both ---
    s.cmd("run musedit axelf", 12)
    s.keys(["v"]); time.sleep(2.5)                  # edit half 2 ...
    s.keys(["i"]); time.sleep(0.8)                  #   a row of silence: always a change
    s.keys(["v"]); time.sleep(2.5)                  # ... and leave half 1 clean
    s.keys(["q"])
    said = ""
    for _ in range(20):
        time.sleep(0.15)
        said = s.screen()[0]
        if "unsaved" in said:
            break
    s.note("the quit warns about the half that is not on screen: %r" % said)
    s.keys(["i"]); time.sleep(0.8)                  # an edit of half 1's own
    s.keys([0x53])                                  # one save, from half 1
    said = ""
    for _ in range(20):
        time.sleep(0.15)
        said = s.screen()[0]
        if "saved" in said:
            break
    s.note("one save from half 1: %r" % said)
    s.keys(["q"]); time.sleep(3)

    # --- B4: a new tune asked for as a pair ---
    s.cmd("run musedit zzsong 2", 12)
    s.note("a new pair's head: %r" % s.screen()[0])
    s.keys(["v"]); time.sleep(2.5)
    s.note("its second half: %r" % s.screen()[0])
    s.keys(["i"]); time.sleep(0.8)                  # a row of silence, so it is not blank
    s.keys(["v"]); time.sleep(2.5)
    s.keys([0x53])                                  # one save: both files come into being
    said = ""
    for _ in range(20):
        time.sleep(0.15)
        said = s.screen()[0]
        if "saved" in said:
            break
    s.note("saving the new pair: %r" % said)
    s.keys(["q"]); time.sleep(3)
    s.cmd("run musedit zzsong", 12)
    s.note("the tune is a pair on the next run: %r" % s.screen()[0])
    s.keys(["v"]); time.sleep(2.5)
    s.note("and its second half is still there: %r" % s.screen()[0])
    s.keys(["q"]); time.sleep(3)

    # --- C2: SPACE plays the half on screen, on its own chip ---
    def chips(n=8, gap=0.3):
        """n samples of each SID's register block, read while the CPU is halted so one
        sample is one instant: two chips can only be compared that way."""
        out = [[], []]
        for _ in range(n):
            out[0].append(s.m.mem_get(0xD400, 0x19)[1])
            out[1].append(s.m.mem_get(0xDE00, 0x19)[1])
            s.m.resume()
            time.sleep(gap)
        return out

    def moved(series):
        return any(x != y for x, y in zip(series, series[1:]))

    s.cmd("run musedit commodo", 12)
    s.keys([" "]); time.sleep(2.5)                  # SPACE: a mono tune, $D400 only
    one, two = chips()
    s.note("mono play: chip 1 moves %s, chip 2 moves %s, child alive %s" %
           (moved(one), moved(two), s.task_states()[3] != 0))
    s.keys([" "]); time.sleep(2.0)
    s.keys(["q"]); time.sleep(3)
    s.cmd("run musedit axelf", 12)
    s.keys(["v"]); time.sleep(2.5)                  # half R on screen
    s.keys([" "]); time.sleep(2.5)                  # plays it on the second chip
    one, two = chips()
    s.note("half R play: chip 1 silent %s, chip 2 moves %s, child alive %s" %
           (set(x for sample in one for x in sample) == {0}, moved(two),
            s.task_states()[3] != 0))
    s.keys(["v"]); time.sleep(0.6)
    s.note("V while the music runs: %r -- still half R: %s" %
           (s.screen()[0], "axelf R" in s.screen()[0]))
    s.keys([" "]); time.sleep(2.0)
    s.keys(["q"]); time.sleep(3)

    # --- B2: a mono tune has no second half ---
    s.cmd("run musedit commodo", 12)
    s.keys(["v"])
    said = ""
    for _ in range(20):
        time.sleep(0.15)
        said = s.screen()[0]
        if "no .str" in said:
            break
    s.note("mono refusal: %r" % said)
    s.snap("mono tune after V", 4)
    s.keys(["i"]); time.sleep(0.8)                  # a change, so the save has work
    s.keys([0x53]); time.sleep(1.5)                 # SHIFT+S
    s.keys(["q"]); time.sleep(3)
finally:
    s.close()

# --- the filesystem, read from the image VICE wrote out on exit ---
names = fslist(s.image)
s.note("files the session left: %s" % [n for n in names if n.startswith("axelf")])
s.note("the working files are gone: %s" % (not [n for n in names
                                               if n.endswith((".wrk", ".wrs"))]))
s.note("the save wrote <base>.str: %s" % (fshash(s.image, "axelf.str")
                                          != fshash(a.image, "axelf.str")))
s.note("a save from half 1 wrote <base>.mus too: %s" % (fshash(s.image, "axelf.mus")
                                                        != fshash(a.image, "axelf.mus")))
s.note("a mono tune's save made no <base>.str: %s" % ("commodo.str" not in names
                                                      and "commodo.mus" in names))
s.note("the pair a new tune asked for: %s" % (["zzsong.mus", "zzsong.str"] ==
                                              sorted(n for n in names
                                                     if n.startswith("zzsong"))))
s.note("both are still in the directory: %s" % ("axelf.mus" in names
                                                and "axelf.str" in names))
s.flush()
