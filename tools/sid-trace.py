#!/usr/bin/env python3
"""sid-trace.py -- the SID register trace, the mono-regression oracle.

Samples the 25 writeable registers ($D400-$D418, and optionally a second chip such
as $DE00) together with the player's published song tick ($401B/$401C), and keeps
the LAST state seen for each tick: the state that jiffy settled on.

Comparing by TICK, not by wall clock, is what makes two runs comparable. A tune
played with `repeats 0` never restarts, so two runs sample different parts of it;
the ticks they do share must agree. `--compare` intersects the two tick sets and
fails on any tick whose state differs.

    python tools/sid-trace.py --seconds 20 --out temp/mono-before.txt
    ...rebuild, reseed...
    python tools/sid-trace.py --seconds 20 --out temp/mono-after.txt
    python tools/sid-trace.py --compare temp/mono-before.txt temp/mono-after.txt

Sample SPARSELY -- the default is one sample a second, and that is deliberate. Every
sample halts the CPU, so a dense trace (5 ms against a ~17 ms jiffy) stalls the music
audibly and holds notes, which is a property of the measuring, not of the player. One
halt a second is under 1% of the time and leaves playback intact.

The machine must already be playing (e.g. `run sidplay tetris 1 0` typed through
tools/vice-drive.py).
"""

import argparse
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import shots  # noqa: E402

TICK_LO = 0x401B        # SID_POS_BLOCK + 6: the song's jiffy count, 16-bit


def load(path):
    ticks = {}
    for line in Path(path).read_text(encoding="ascii").splitlines():
        parts = line.split()
        if len(parts) < 2 or parts[0].startswith("#"):
            continue
        ticks[int(parts[0], 16)] = " ".join(parts[1:])
    return ticks


def compare(a, b):
    ta, tb = load(a), load(b)
    common = sorted(set(ta) & set(tb))
    if not common:
        print("no common ticks -- the two runs never played the same jiffy")
        return 1
    bad = [t for t in common if ta[t] != tb[t]]
    print("ticks: %d in %s, %d in %s, %d common, %d differ" %
          (len(ta), Path(a).name, len(tb), Path(b).name, len(common), len(bad)))
    for t in bad[:10]:
        print("  tick %04x" % t)
        print("    a: %s" % ta[t])
        print("    b: %s" % tb[t])
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--port", type=int, default=6510, help="binary monitor port")
    ap.add_argument("--base", type=lambda t: int(t, 0), action="append",
                    help="$D400 and, for a stereo player, the second chip (e.g. 0xde00)")
    ap.add_argument("--seconds", type=float, default=20.0)
    ap.add_argument("--interval", type=float, default=1.0,
                    help="seconds between samples; keep it well above a jiffy (17 ms) "
                         "or the halt-to-sample stalls the music")
    ap.add_argument("--out")
    ap.add_argument("--compare", nargs=2, metavar=("A", "B"),
                    help="compare two traces by song tick and exit")
    args = ap.parse_args()

    if args.compare:
        return compare(args.compare[0], args.compare[1])

    bases = args.base or [0xD400]
    m = shots.Monitor(args.port, timeout=10.0)
    m.resume()

    per_tick = {}
    t_end = time.time() + args.seconds
    while time.time() < t_end:
        time.sleep(args.interval)
        state = " ".join(m.mem_get(b, 0x19)[1].hex() for b in bases)
        tick = m.mem_get(TICK_LO, 2)[1]
        m.resume()
        per_tick[tick[1] << 8 | tick[0]] = state

    lines = ["%04x %s" % (t, per_tick[t]) for t in sorted(per_tick)]
    text = "\n".join(lines) + "\n"
    print("bases: %s" % ", ".join("$%04X" % b for b in bases))
    print("ticks captured: %d over %.1f s" % (len(per_tick), args.seconds))
    if per_tick:
        print("tick range: %04x..%04x" % (min(per_tick), max(per_tick)))
    if args.out:
        Path(args.out).write_text(text, encoding="ascii")
        print("written: %s" % args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
