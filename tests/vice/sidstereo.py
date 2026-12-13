"""Two SID chips: a `.mus` + `.str` pair, mirror mode, and a one-chip machine.

Two sessions, each booted from a copy of the image. The first has VICE's second
6581 at $DE00 and puts the same tune on the chips four ways: one tune (mode 4,
which must leave the second chip alone), a pair (mode 3 -- both register blocks
move and differ), a pair killed while it plays, and mirror mode (mode 5 -- the
two blocks agree register for register, because every write goes to both chips a
few instructions apart). The second session has ONE chip, and pins what happens
there: the pair path still loads and the left channel plays.

A SID is write-only, so the base a player publishes at $401E/$401F is the whole
record of which chip it thinks it is driving; the machine's chip count cannot be
read back, which is why the one-chip session expects no message.

    python tests/vice/sidstereo.py --image reu/REU.bin [--prg ... --sym ...]

Every address comes from --sym, so the session follows the build it runs against.
"""
import re
import shutil
import sys
import time

from vicetest import ROOT, Session, arg_parser

REGS = 0x19                     # the 25 registers a voice+filter block covers
PS_ROW = re.compile(r"^\s*(\d\d)\s+\d{3}\s+\$[0-9a-fA-F]{4}\s+(\S.*)$")
PS_HDR = "id pri addr name"
CHIP1, CHIP2 = 0xD400, 0xDE00
FREQ = (0x00, 0x07, 0x0E)       # the three frequency low bytes
CTRL = (0x04, 0x0B, 0x12)       # the three control registers
VOL = 0x18

a = arg_parser(__doc__, "vice-sidstereo.txt").parse_args()
fails = []


def make_test_pair(image):
    """A copy of the image with `katmand.str` beside `katmand.mus` -- the same tune
    as both halves, so each stream executes the same FLG and the two published flag
    bytes must both take its value. Written to a copy: the image named on the
    command line is never touched.

    It also writes `msnum.mus`/`msnum.str`: `tetris` -- which declares no measure in
    any voice -- with `MS# 300` at the head of the left half's voice 1 and `MS# 700` at
    the head of the right half's. The two halves are otherwise the same tune, so a
    word shared between the streams would read the same number twice, and neither
    stream can declare again to hide it. **Both are above 255 on purpose**: the
    measure's high part rides in the command byte's two top bits, and a small value
    has a zero high byte whichever way the decoder is written."""
    import reufs
    out = ROOT / "temp" / "sidstereo-image.bin"
    shutil.copyfile(image, out)
    img = reufs.ReuImage(out)
    tune = img.get("katmand.mus")

    def declared(base, measure):
        """The tune with one `MS# measure` at the head of voice 1. The measure's high
        part rides in the command byte's two top bits, so a value ABOVE 255 is what
        proves the decoder keeps it -- 5 and 9 have a zero high part either way."""
        head = bytes([0x1E | ((measure >> 8) << 6), measure & 0xFF])
        voice1 = (base[2] | (base[3] << 8)) + len(head)
        return (bytes(base[:2])
                + bytes([voice1 & 0xFF, voice1 >> 8, base[4], base[5], base[6], base[7]])
                + head + bytes(base[8:]))

    tetris = img.get("tetris.mus")
    img.put("msnum.mus", declared(tetris, 300))
    img.put("msnum.str", declared(tetris, 700))
    img.put("katmand.str", tune)
    img.save()
    return str(out)


def check(tag, ok, detail=""):
    print("%-58s %s%s" % (tag, "ok" if ok else "FAIL",
                          "" if ok or not detail else " -- " + detail), flush=True)
    if not ok:
        fails.append(tag)


def trace(s, bases, n=20, gap=0.25):
    """n samples of each chip, `gap` seconds apart. A series shows what a set of
    reads cannot -- that the player is still writing -- and reading every chip
    while the CPU stays halted makes one sample ONE INSTANT, which is the only
    way two chips playing different tunes can be compared at all."""
    out = [[] for _ in bases]
    for _ in range(n):
        for i, base in enumerate(bases):
            out[i].append(s.m.mem_get(base, REGS)[1])
        s.m.resume()
        time.sleep(gap)
    return out


def moves(samples):
    return any(x != y for x, y in zip(samples, samples[1:]))


def differs(one, two, offsets):
    return any(x[o] != y[o] for x, y in zip(one, two) for o in offsets)


def ps_rows(s):
    """The data rows of the NEWEST `ps` listing, as (id, name).

    Two things make the screen harder to read than it looks: the rows of every
    earlier listing are still above this one, and the command line that started
    the player (`run sidplay axelf 1 0 0 3`) is up there too, with `1` as its
    first number. So the parse starts after the last `id pri addr name` header
    and every row must carry the `$addr` column."""
    s.cmd("ps", 2.0)
    lines = s.screen()
    start = [i for i, line in enumerate(lines) if line.strip() == PS_HDR]
    if not start:
        raise SystemExit("cannot find a ps header on the screen")
    out = []
    for line in lines[start[-1] + 1:]:
        m = PS_ROW.match(line)
        if m:
            out.append((int(m.group(1)), m.group(2).strip()))
    return out


def named(rows, name):
    return [row for row in rows if row[1].split()[0:1] == [name]]


def sid_id(s):
    """The slot sidplay holds, from the newest listing that carries it."""
    for slot, name in reversed(ps_rows(s)):
        if name.split()[0:1] == ["sidplay"]:
            return slot
    return None


def kill_sidplay(s):
    """Kill the player and show that it was the player: a wrong id here would
    take the shell out and every later step would be measuring a dead machine."""
    slot = sid_id(s)
    check("the player's id is known", slot is not None)
    print("sidplay is slot %s" % slot, flush=True)
    s.cmd("kill %d" % slot, 3)
    after = ps_rows(s)
    check("kill %d left no sidplay running" % slot, not named(after, "sidplay"))
    check("kill %d left the shell alive" % slot, bool(named(after, "shell")))
    return slot


def play(s, mode, wait=4.0):
    s.cmd("run sidplay axelf 1 0 0 %d" % mode, wait)
    check("mode %d: the player is running" % mode, sid_id(s) is not None)


def clocks(s):
    """Both published play clocks, read while the CPU is halted: stream 0's is
    inside the position block (SID_POS_TICK), stream 1's is the pair's own two
    bytes. One instant, so a difference is a difference and not two reads apart."""
    block = s.m.mem_get(s.S["sidPosBlock"], 8)[1]
    second = s.m.mem_get(s.S["sidPosTick2Byte"], 2)[1]
    s.m.resume()
    return (block[6] | (block[7] << 8)), (second[0] | (second[1] << 8))


def flags(s):
    """Both published tune flags at one instant: `sidFlag` (stream 0) and
    `sidFlag2` (stream 1). A pair plays two streams that each set their own."""
    one = s.m.mem_get(s.S["sidFlagByte"], 1)[1]
    two = s.m.mem_get(s.S["sidFlag2Byte"], 1)[1]
    s.m.resume()
    return one[0], two[0]


def base(s):
    return list(s.peek("sidChip2LoByte", 2))


def measures(s):
    """Both published MS# declarations at one instant: stream 0's word and stream 1's."""
    one = s.m.mem_get(s.S["sidMeasureByte"], 2)[1]
    two = s.m.mem_get(s.S["sidMeasure2Byte"], 2)[1]
    s.m.resume()
    return one[0] | (one[1] << 8), two[0] | (two[1] << 8)


# =====================================================================
#  Two chips
# =====================================================================
a.image = make_test_pair(a.image)
s = Session(a)
tick = "tickCount" if "tickCount" in s.S else "tickCountByte"
try:
    t0 = s.peek(tick)[0]
    time.sleep(1.0)
    t1 = s.peek(tick)[0]
    check("the machine is running", ((t1 - t0) & 0xFF) > 20, "tickCount %02x -> %02x" % (t0, t1))

    # --- one tune: the second chip must not be written at all ---
    play(s, 4)
    one1, one2 = trace(s, (CHIP1, CHIP2))
    check("mode 4: the first chip moves", moves(one1))
    check("mode 4: the second chip is untouched", not moves(one2),
          "saw %d distinct samples" % len(set(map(bytes, one2))))
    check("mode 4 publishes no second base", base(s) == [0, 0], "publishes %s" % base(s))
    check("A1: a mono play leaves stream 1's clock at zero", clocks(s)[1] == 0, str(clocks(s)))
    s.snap("one tune on chip 1", 3)
    kill_sidplay(s)

    # --- the pair ---
    play(s, 3)
    pair1, pair2 = trace(s, (CHIP1, CHIP2))
    check("mode 3: both chips move", moves(pair1) and moves(pair2))
    check("mode 3: the blocks differ in frequency", differs(pair1, pair2, FREQ))
    check("mode 3: the blocks differ in voice control", differs(pair1, pair2, CTRL))
    check("mode 3: both volumes are set", pair1[-1][VOL] != 0 and pair2[-1][VOL] != 0,
          "chip1 $18=%02x chip2 $18=%02x" % (pair1[-1][VOL], pair2[-1][VOL]))
    check("mode 3 publishes the second base", base(s) == [0x00, 0xDE], "plays %s" % base(s))

    # A1: each stream publishes its own play clock
    k0 = clocks(s)
    time.sleep(1.5)
    k1 = clocks(s)
    check("A1: stream 0's clock advances", k0[0] != k1[0], "%s -> %s" % k0)
    check("A1: stream 1's clock advances", k0[1] != k1[1], "%s -> %s" % k1)
    print("pair clocks: %s then %s (equal is correct: one jiffy each)" % (k0, k1), flush=True)
    s.snap("a pair on both chips", 3)

    # --- the kill must reach both blocks: it is the player that hushes them ---
    kill_sidplay(s)
    live1, live2 = trace(s, (CHIP1, CHIP2), n=4)
    check("kill: the first block reads zero", set(live1[0]) == {0}, str(list(live1[0])))
    check("kill: the second block reads zero", set(live2[0]) == {0}, str(list(live2[0])))
    print("after a kill the published base reads %s -- see 7.2 in the plan"
          % base(s), flush=True)

    # --- auto mode puts a pair back after the kill ---
    play(s, 0)
    back1, back2 = trace(s, (CHIP1, CHIP2), n=12)
    check("mode 0 (auto): the pair restarts on both chips", moves(back1) and moves(back2))
    kill_sidplay(s)
    s.cmd("sidrst", 2)

    # --- mirror: one stream, both chips, register for register ---
    play(s, 5)
    mir1, mir2 = trace(s, (CHIP1, CHIP2))
    agree = sum(1 for x, y in zip(mir1, mir2) if x == y)
    check("mode 5: both chips move", moves(mir1) and moves(mir2))
    check("mode 5: the blocks agree in %d/%d samples" % (agree, len(mir1)),
          agree >= len(mir1) - 1, "a persistent difference is the fault; one sample may straddle a write")
    check("mode 5 publishes the second base", base(s) == [0x00, 0xDE], "plays %s" % base(s))
    s.snap("mirror on both chips", 3)
    kill_sidplay(s)
    s.cmd("sidrst", 2)

    # --- A2: each stream's FLG lands in its own byte ---
    s.cmd("run sidplay katmand", 4)          # katmand.str makes it a pair
    seen = set()
    for _ in range(48):
        seen.add(flags(s))
        time.sleep(0.25)
    left = [f[0] for f in seen if f[0]]
    right = [f[1] for f in seen if f[1]]
    check("A2: stream 0's FLG reaches sidFlag", bool(left), str(sorted(seen)))
    check("A2: stream 1's FLG reaches sidFlag2", bool(right), str(sorted(seen)))
    print("katmand pair flags: %s" % sorted(seen), flush=True)
    kill_sidplay(s)
    s.cmd("sidrst", 2)
    s.cmd("run sidplay axelf 1 0 0 4", 4)     # a mono tune that sets no FLG
    check("A2: a new play starts with both flags at zero", flags(s) == (0, 0), str(flags(s)))
    kill_sidplay(s)
    s.cmd("sidrst", 2)

    # --- A3: the right half alone, on the second chip ($D400 untouched) ---
    s.cmd("run sidplay axelf 1 0 0 6", 4)
    solo1, solo2 = trace(s, (CHIP1, CHIP2), n=10, gap=0.3)
    check("A3: mode 6 moves the second chip", moves(solo2))
    quiet = set(x for sample in solo1 for x in sample)
    check("A3: mode 6 leaves the first chip silent", quiet == {0}, str(sorted(quiet)))
    check("A3: mode 6 publishes the second base", base(s) == [0x00, 0xDE], "plays %s" % base(s))
    kill_sidplay(s)
    hushed = set(x for sample in trace(s, (CHIP2,), n=2)[0] for x in sample)
    check("A3: killing mode 6 hushes the second chip", hushed == {0}, str(sorted(hushed)))
    s.cmd("sidrst", 2)

    # --- A4: the measure each stream declares ---
    s.cmd("run sidplay msnum 1 0 0 3", 4)     # a pair: the left declares 300, the right 700
    check("A4: the player is running", sid_id(s) is not None)
    seen = set()
    for _ in range(24):
        seen.add(measures(s))
        time.sleep(0.25)
    check("A4: each stream publishes its own declaration", seen == {(300, 700)},
          str(sorted(seen)))
    print("msnum pair measures: %s" % sorted(seen), flush=True)
    kill_sidplay(s)
    s.cmd("sidrst", 2)
    s.cmd("run sidplay axelf 1 0 0 4", 4)     # a tune that declares no measure
    check("A4: a new play starts with both measures at zero", measures(s) == (0, 0),
          str(measures(s)))
    kill_sidplay(s)
    s.cmd("sidrst", 2)
finally:
    s.close()


# =====================================================================
#  One chip
# =====================================================================
a.port += 1                     # its own monitor port: the first may still be closing
a.out = str(ROOT / "temp" / "vice-sidstereo-1chip.txt")
s = Session(a, second_sid=False)
try:
    play(s, 3)
    solo = trace(s, (CHIP1,))[0]
    check("one chip, mode 3: the left channel plays", moves(solo))
    bad = [line.strip() for line in s.screen() if "no sid2" in line]
    check("one chip, mode 3: no refusal message", not bad, " | ".join(bad))
    check("one chip: the player still publishes $DE00", base(s) == [0x00, 0xDE], "plays %s" % base(s))
    s.snap("a pair on a one-chip machine", 4)
    kill_sidplay(s)

    play(s, 0)
    check("one chip, mode 0 (auto): the left channel plays", moves(trace(s, (CHIP1,), n=12)[0]))
    kill_sidplay(s)
    s.cmd("sidrst", 2)
finally:
    s.close()


print("two-SID player: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)

