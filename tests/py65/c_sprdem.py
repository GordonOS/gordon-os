"""py65: csprdm1 and csprdm2 are the C clones of sprdemo.

All three tasks are run from the same relocated pool page with the same kernel
RNG sequence, the same frame clock and scripted key reads.  Every sprite call
the C demos make -- sheet, frame, colour/register, and the per-frame positions
-- must be identical to sprdemo.inc: the initial random launch, wall bounces,
ellipse collision tests and the closing-direction reflections.

Usage: python tests/py65/c_sprdem.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402
from py65prolog import to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


q = to_screen("q")[0]
keys = [0] * 120 + [q]
asm = CTask(ROOT, "sprdemo", page=0x60, slot=1, keys=keys, frame_clock=True)
asm.run(limit=30000000)
hitT = [21, 21, 21, 21, 21, 21, 21, 21, 20, 20, 20, 19,
        19, 18, 18, 17, 16, 15, 14, 13, 12, 11, 9, 6]

for task in ("csprdm1", "csprdm2"):
    c = CTask(ROOT, task, page=0x60, slot=1, keys=keys, frame_clock=True)
    c.run(limit=30000000)

    check(task + " is relocatable, takes args and is re-runnable",
          (c.flags & 0x29) == 0x29, "flags=%02X" % c.flags)
    check(task + " disables the cursor before taking the display, like sprdemo",
          c.calls.index(("kDisableCursor",)) < c.calls.index(("kSwitchView", 1)) and
          asm.calls.index(("kDisableCursor",)) < asm.calls.index(("kSwitchView", 1)),
          c.calls[:8])
    check(task + " makes the same sprite calls as sprdemo over 120 frames",
          c.sprite_calls == asm.sprite_calls,
          "sprdemo=%d %s=%d first=%r" % (
              len(asm.sprite_calls), task, len(c.sprite_calls),
              next(((i, a, b) for i, (a, b) in enumerate(zip(asm.sprite_calls,
                                                             c.sprite_calls))
                    if a != b), None)))
    pos = [call for call in c.sprite_calls if call[0] == "kSpritePos"]
    frames = [pos[i:i + 8] for i in range(0, len(pos), 8)]
    wall = any(x in (24, 320) or y in (50, 229) for _, _, x, y in pos)
    contacts = 0
    for fr in frames[1:]:
        at = {slot: (x, y) for _, slot, x, y in fr}
        for i in range(8):
            for j in range(i + 1, 8):
                dx = abs(at[i][0] - at[j][0])
                dy = abs(at[i][1] - at[j][1])
                if dx < 24 and dy < hitT[dx]:
                    contacts += 1
    check(task + " trace contains wall bounces and ball-ball contacts",
          wall and contacts > 0, "wall=%r contacts=%d" % (wall, contacts))
    check(task + " has no text output", c.screen.text() == "")

print("FAILS:", fails)
sys.exit(1 if fails else 0)
