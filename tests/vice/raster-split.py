"""Raster splits (docs/kernel.md, Frame state) in a running system: where they land.

A probe hook goes into gfx.lib's scratch block ($FF00, unused while nothing
flood-fills) as the displayed task's frame hook: at the frame call (X = 0) it asks
for a split at LINE, and at the split it stores the raster line it sees. The split
must reach the hook within a line of LINE -- on the shell, idle, and on BASIC while
it prints and scrolls non-stop: its scroll's REU transfers run inside printChar's
`sei`, and splitGate holds each piece back so that none overlaps the split. Then a
chain: splits 8 lines apart from line 100 to 196 must all run, every frame.

    python tests/vice/raster-split.py --image temp/REU-x.bin

The scratch bytes are only written in this session's copy of the machine.
"""
import sys
import time
import collections

from vicetest import Session, arg_parser, RETURN

a = arg_parser(__doc__, "vice-raster-split.txt").parse_args()
s = Session(a)
fails = []
KB = s.S["kbFocus"]
LO, HI = s.S["taskHookLo"], s.S["taskHookHi"]
SL_LO, SL_HI = s.S["splitLineLo"], s.S["splitLineHi"]
HOOK, SEEN = 0xFF00, 0xFF40


def check(tag, ok, detail=""):
    s.note("%-62s %s %s" % (tag, "ok" if ok else "FAIL", detail))
    if not ok:
        fails.append(tag)


def probe(line):
    """The probe hook for LINE: X = 0 asks for it, X > 0 stores $D012/$D011."""
    return [0xE0, 0x00, 0xD0, 0x0B,                       # cpx #0 / bne seen
            0xA9, line, 0x8D, SL_LO & 0xFF, SL_LO >> 8,    # lda #line / sta splitLineLo
            0xA9, 0x00, 0x8D, SL_HI & 0xFF, SL_HI >> 8,    # lda #0 / sta splitLineHi
            0x60,
            0xAD, 0x12, 0xD0, 0x8D, SEEN & 0xFF, SEEN >> 8,  # seen: lda $d012 / sta SEEN
            0xAD, 0x11, 0xD0, 0x8D, (SEEN + 1) & 0xFF, (SEEN + 1) >> 8,
            0x60]


def lines_seen(slot, line, samples=60):
    s.poke(HOOK, probe(line))
    s.poke(SEEN, [0, 0])
    s.poke(HI + slot, [0]); s.poke(LO + slot, [HOOK & 0xFF]); s.poke(HI + slot, [HOOK >> 8])
    time.sleep(0.3)
    c = collections.Counter()
    for _ in range(samples):
        v = s.rd(SEEN, 2)
        c[v[0] | ((v[1] & 0x80) << 1)] += 1
        time.sleep(0.03)
    return c


try:
    slot = s.rd(KB)[0]
    for label in ("the shell, idle", "BASIC, printing and scrolling"):
        if label.startswith("BASIC"):
            s.poke(HI + slot, [0])
            s.cmd("run basic", 10)
            slot = s.rd(KB)[0]
            s.keys(list('10 print "gordon os scrolls ";:goto 10') + [RETURN]); time.sleep(1)
            s.cmd("run", 2)
        for line in (60, 100, 150, 200, 240):
            c = lines_seen(slot, line)
            ok = set(c) <= {line - 1, line}
            check("%s: a split at %d reaches the hook on line %d or %d" % (label, line, line - 1, line),
                  ok, str(sorted(c.items())))
    #  The chain: event 0 asks for 100, event k for 100 + 8k, up to 196 (13 splits);
    #  the hook counts its splits and keeps the last frame's count at $FF42.
    chain = [0xE0, 0x00, 0xD0, 0x0F,                          # cpx #0 / bne split
             0xAD, 0x41, 0xFF, 0x8D, 0x42, 0xFF,              # lda $FF41 / sta $FF42
             0xA9, 0x00, 0x8D, 0x41, 0xFF,                    # lda #0 / sta $FF41
             0xA9, 100, 0xD0, 0x0D,                           # lda #100 / bne ask
             0xEE, 0x41, 0xFF,                                # split: inc $FF41
             0x8A, 0x0A, 0x0A, 0x0A, 0x69, 100,               # txa / x8 / adc #100
             0xC9, 197, 0xB0, 0x08,                           # cmp #197 / bcs done
             0x8D, SL_LO & 0xFF, SL_LO >> 8,                  # ask: sta splitLineLo
             0xA9, 0x00, 0x8D, SL_HI & 0xFF, SL_HI >> 8,      # lda #0 / sta splitLineHi
             0x60]                                            # done: rts
    s.poke(HOOK, chain); s.poke(0xFF41, [0, 0])
    s.poke(HI + slot, [0]); s.poke(LO + slot, [HOOK & 0xFF]); s.poke(HI + slot, [HOOK >> 8])
    time.sleep(0.5)
    c = collections.Counter(s.rd(0xFF42)[0] for _ in range(20))
    check("a chain of splits 8 lines apart (100-196): all 13 run every frame", set(c) == {13},
          str(sorted(c.items())))
    s.poke(HI + slot, [0])
finally:
    s.close()
print("raster split: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)
