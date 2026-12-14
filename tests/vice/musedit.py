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

#  A CONTROLLED pair, written into a copy of the image BEFORE the session boots (the
#  filesystem the machine sees lives in the emulator's REU, so a file added later is
#  not there for it): tetris twice, each half with one MS# at the head of voice 1, so
#  the two published words say which stream is which. Sharing windows 3-5 between the
#  streams is what makes a pair affordable while the editor is up.
sys.path.insert(0, str(ROOT / "tools"))
import shutil

import reufs

_pair = ROOT / "temp" / ("musedit-pair-%s.bin" % Path(a.image).stem)
shutil.copyfile(a.image, _pair)
_r = reufs.ReuImage(_pair)
_t = _r.get("tetris.mus")


def declared(base, measure):
    voice1 = (base[2] | (base[3] << 8)) + 2
    return (bytes(base[:2])
            + bytes([voice1 & 0xFF, voice1 >> 8, base[4], base[5], base[6], base[7]])
            + bytes([0x1E, measure]) + bytes(base[8:]))


_r.put("msnum.mus", declared(_t, 5))
_r.put("msnum.str", declared(_t, 9))
_r.save()
a.image = str(_pair)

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
    s.note("pair head: %r -- half marker: %s" % (pair_head, "axelf L" in pair_head))
    s.snap("musedit on a pair", 4)
    s.keys(["q"]); time.sleep(2)
    s.cmd("run musedit commodo", 12)
    mono_head = s.screen()[0]
    s.note("mono head: %r -- no marker: %s" % (mono_head, "commodo L" not in mono_head and "commodo R" not in mono_head))
    s.keys(["q"]); time.sleep(2)

    # --- B2: V trades halves, and the half on screen is the one that is saved ---
    def grid():
        """The band's lines, with the cursor glyph blanked: a half switch keeps the
        cursor where it was and only the music under it is new."""
        return [r.replace(">", " ").rstrip() for r in s.screen()[1:21]]

    s.cmd("run musedit axelf", 12)
    half1 = s.screen()[0]
    grid1 = grid()
    s.note("half 1 head: %r -- marker: %s" % (half1, "axelf L" in half1))
    s.keys(["v"]); time.sleep(2.5)
    half2 = s.screen()[0]
    grid2 = grid()
    s.note("half 2 head: %r -- marker: %s" % (half2, "axelf R" in half2))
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
    #  A switch keeps the place: half 1 comes back at the window row and cursor line
    #  half 2 was left at (the note scrolled it), not at the top it opened on. So the
    #  first check is that it is half 1's own music, without half 2's note; the second
    #  walks the cursor back to the top and compares the grid with the one it opened on.
    back = s.screen()
    s.note("back on half 1: %r -- the left half, without half 2's note: %s" %
           (back[0], "axelf L" in back[0] and "C-4" not in " ".join(back)))
    for _ in range(30):
        s.keys([0x85], gap=0.08)                   # CRSR up, to the tune's top
    time.sleep(1.0)
    s.note("back on half 1, at its top: the grid is the one it opened on: %s" % (grid() == grid1))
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

    # --- C2: SPACE plays BOTH halves of a pair, one chip each ---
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

    def silence(series):
        return set(x for sample in series for x in sample) == {0}

    def measures():
        """The MS# each stream declares -- A4's two published words."""
        one = bytes(s.m.mem_get(S["sidMeasureByte"], 2)[1])
        two = bytes(s.m.mem_get(S["sidMeasure2Byte"], 2)[1])
        s.m.resume()
        return one[0] | (one[1] << 8), two[0] | (two[1] << 8)

    s.cmd("run musedit commodo", 12)
    s.keys([" "]); time.sleep(2.5)                  # SPACE: a mono tune, $D400 only
    one, two = chips()
    s.note("mono play: chip 1 moves %s, chip 2 silent %s, child alive %s" %
           (moved(one), silence(two), s.task_states()[3] != 0))
    s.keys([" "]); time.sleep(2.0)
    s.keys(["q"]); time.sleep(3)

    #  A CONTROLLED pair: the same tune twice, each half declaring a different measure,
    #  so which stream is which is visible in the published words.
    s.cmd("run musedit msnum", 12)
    s.keys([" "]); time.sleep(3.0)
    one, two = chips(10, 0.35)
    said = bad_text()
    s.note("pair play: chip 1 moves %s, chip 2 moves %s, blocks differ %s, child alive %s" %
           (moved(one), moved(two),
            sum(1 for x, y in zip(one, two) if x != y), s.task_states()[3] != 0))
    s.note("pair play: measures %s (left 5, right 9), error text %r, head %r" %
           (measures(), said, s.screen()[0]))
    s.snap("musedit playing a pair", 25)
    s.keys([" "]); time.sleep(2.0)
    s.keys(["v"]); time.sleep(1.5)                  # half R on screen
    s.keys([" "]); time.sleep(3.0)                  # the same pair, from the other view
    s.note("pair play from half R: measures %s (still left 5, right 9), head %r" %
           (measures(), s.screen()[0]))
    s.keys([" "]); time.sleep(2.0)
    s.keys(["q"]); time.sleep(3)

    # --- and a REAL pair: axelf's two different tunes, one per chip ---
    s.cmd("run musedit axelf", 12)
    s.keys([" "]); time.sleep(3.0)
    one, two = chips(8, 0.35)
    s.note("axelf pair: chip 1 moves %s, chip 2 moves %s, blocks differ %d/8, child alive %s" %
           (moved(one), moved(two),
            sum(1 for x, y in zip(one, two) if x != y), s.task_states()[3] != 0))
    s.note("axelf pair: error text %r, head %r" % (bad_text(), s.screen()[0]))
    s.snap("musedit playing axelf as a pair", 25)
    s.keys([" "]); time.sleep(2.0)
    s.keys(["q"]); time.sleep(3)

    # --- V keeps the place: the other half opens at the same TICK ---
    s.cmd("run musedit axelf", 12)
    s.keys([" "]); time.sleep(4.0)                  # play into the tune
    s.keys([" "]); time.sleep(1.5)                  # stop: the cursor stays on that row
    before = s.screen()[0]
    s.keys(["v"]); time.sleep(3.0)                  # the other half, at the same tick
    after = s.screen()[0]
    s.keys(["v"]); time.sleep(3.0)                  # and back again
    back = s.screen()[0]
    s.note("half switch keeps the tick: %r -> %r -> back to %r (same as before: %s)"
           % (before, after, back, back == before))
    s.note("the switch did NOT start at the top: %s" % ("BAR 1 R" not in after))
    s.snap("musedit after a half switch", 10)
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
