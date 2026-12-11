"""Boot, drive one scene, and quit with an exit screenshot (PNG), to look at the
sprites (or anything else) on two builds side by side.

    python tests/vice/shot.py --image temp/REU-x.bin --scene grknoid --png temp/grknoid.png

Scenes: sprdemo, sprmult (32 virtual sprites), grknoid (attract -> play, ball
served), grpaint (pointer).
"""
import time
from pathlib import Path

from vicetest import Session, arg_parser, shots

p = arg_parser(__doc__, "vice-shot.txt")
p.add_argument("--scene", required=True, choices=("sprdemo", "sprmult", "grknoid", "grpaint"))
p.add_argument("--png", required=True)
a = p.parse_args()
png = Path(a.png).resolve()
s = Session(a, extra_vice_args=("-exitscreenshot", str(png)))
try:
    if a.scene == "sprdemo":
        s.cmd("run sprdemo", 5)
    elif a.scene == "sprmult":
        s.cmd("run sprmult", 6)
    elif a.scene == "grknoid":
        s.cmd("run grknoid", 5)
        s.keys(["j"]); time.sleep(0.8)
        s.m.press_hold(shots.SPECIAL["SPACE"], 0.4); time.sleep(1.5)
    elif a.scene == "grpaint":
        s.poke(s.S["mouseKind"], [1])
        s.cmd("run grpaint shot", 6)
    s.note("task states: %s" % s.task_states())
finally:
    s.close()
time.sleep(3)
print("screenshot written:", png.exists(), png)
