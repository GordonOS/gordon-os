"""Frame hooks (docs/kernel.md, Frame state) in a running system.

Two 4-byte hooks -- `inc COUNTER / rts`, one counter each -- go into gfx.lib's
scratch block ($FF00, unused while nothing flood-fills): one is the shell's, the
other spirog's. A hook must run once per frame while
its own task is displayed (its count keeps pace with frameCount) and not at all while
the other task's screen is; with taskHookHi = 0 it stops.

    python tests/vice/frame-hook.py --image temp/REU-x.bin

The scratch bytes are only written in this session's copy of the machine.
"""
import sys
import time

from vicetest import Session, arg_parser

a = arg_parser(__doc__, "vice-frame-hook.txt").parse_args()
s = Session(a)
fails = []
HOOK_A, COUNT_A = 0xFF00, 0xFF40          # the shell's
HOOK_B, COUNT_B = 0xFF04, 0xFF41          # spirog's
FRAME_COUNT = 0xCFFF
KB_FOCUS = s.S.get("kbFocus", 0xE1FF)
HOOK_LO, HOOK_HI = s.S["taskHookLo"], s.S["taskHookHi"]


def check(tag, ok, detail=""):
    s.note("%-60s %s %s" % (tag, "ok" if ok else "FAIL", detail))
    if not ok:
        fails.append(tag)


def counts(seconds=1.0):
    """(shell hook calls, spirog hook calls, frames) over `seconds`, 8 bits each."""
    a0, b0, f0 = s.rd(COUNT_A)[0], s.rd(COUNT_B)[0], s.rd(FRAME_COUNT)[0]
    time.sleep(seconds)
    a1, b1, f1 = s.rd(COUNT_A)[0], s.rd(COUNT_B)[0], s.rd(FRAME_COUNT)[0]
    return (a1 - a0) & 0xFF, (b1 - b0) & 0xFF, (f1 - f0) & 0xFF


def every_frame(calls, frames):
    return calls > 20 and abs(calls - frames) <= 3


def set_hook(slot, addr):
    s.poke(HOOK_HI + slot, [0])
    s.poke(HOOK_LO + slot, [addr & 0xFF])
    s.poke(HOOK_HI + slot, [addr >> 8])


try:
    shell = s.rd(KB_FOCUS)[0]
    s.poke(COUNT_A, [0, 0])
    s.poke(HOOK_A, [0xEE, COUNT_A & 0xFF, COUNT_A >> 8, 0x60])   # inc COUNT_A / rts
    s.poke(HOOK_B, [0xEE, COUNT_B & 0xFF, COUNT_B >> 8, 0x60])   # inc COUNT_B / rts
    set_hook(shell, HOOK_A)
    ca, cb, frames = counts()
    check("the shell displayed: its hook runs every frame", every_frame(ca, frames) and cb == 0,
          "%d / %d calls, %d frames" % (ca, cb, frames))
    s.cmd("help", 2)
    check("the shell still works", any("help clear view" in l for l in s.screen()))
    s.cmd("run spirog", 4)
    spirog = s.rd(KB_FOCUS)[0]
    set_hook(spirog, HOOK_B)
    ca, cb, frames = counts()
    check("spirog displayed: its hook runs, the shell's does not",
          spirog != shell and ca == 0 and every_frame(cb, frames), "%d / %d calls, %d frames" % (ca, cb, frames))
    s.focus(shell)
    time.sleep(0.3)
    ca, cb, frames = counts()
    check("the shell back: its hook runs again, spirog's does not", every_frame(ca, frames) and cb == 0,
          "%d / %d calls, %d frames" % (ca, cb, frames))
    s.cmd("kill %d" % spirog, 2)
    s.poke(HOOK_HI + shell, [0])
    ca, cb, frames = counts()
    check("taskHookHi = 0: no hook runs", ca == 0 and cb == 0, "%d / %d calls, %d frames" % (ca, cb, frames))
    s.snap("the shell after the hooks", 8)
finally:
    s.close()
print("frame hook: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)
