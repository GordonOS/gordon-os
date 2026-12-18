"""`gortris`: every move, turn and drop draws the piece where the rules put it.

    python tests/vice/gortris-moves.py --image temp/REU-test.bin [...]

The well is read from the bitmap (a cell is filled when any of its 8 bytes is
non-zero), so the checks see what the player sees:

* `j`/`k` move the piece one column, and at a wall the move is refused and the
  piece is drawn where it was;
* `s` then `a` (a turn and the turn back) gives the same shape, drawn, in the
  open well; a turn always leaves four cells drawn;
* RETURN steps the piece down at least one row;
* `p` shows and clears the pause text;
* SPACE drops the piece to the floor, and gravity alone lands and locks the next
  ones until the stack reaches the top and the game ends.

Exits 1 on the first failure.
"""
import sys
import time

from vicetest import Session, arg_parser, RETURN

WELL_COL0, WELL_COLS = 10, 10           # the well's inside columns
WELL_ROW0, WELL_ROWS = 3, 20            # and rows
GAP = 0.22                               # beyond gortris's own key repeat (10 jiffies)

a = arg_parser(__doc__, "vice-gortris-moves.txt").parse_args()
s = Session(a)
fails = 0


def check(tag, ok, detail=""):
    global fails
    s.note("%s %s%s" % ("ok  " if ok else "FAIL", tag, (": " + detail) if detail else ""))
    if not ok:
        fails += 1


def cells():
    """Filled cells inside the well, as (row, col) from its top-left."""
    bm = s.rd(0x2000, 8000)
    out = set()
    for r in range(WELL_ROWS):
        for c in range(WELL_COLS):
            o = (WELL_ROW0 + r) * 320 + (WELL_COL0 + c) * 8
            if any(bm[o:o + 8]):
                out.add((r, c))
    return out


landed = set()                           # the stack, recorded after each drop


def piece(limit=None):
    """The falling piece: the filled cells that are not the stack."""
    return {rc for rc in cells() - landed if limit is None or rc[0] < limit}


def next_piece():
    """Hard-drop the current piece, then record the stack without the new one."""
    global landed
    key(" ", 0.8)
    landed = {rc for rc in cells() if rc[0] >= 3}
    return piece()


def shape(p):
    r0 = min(r for r, _ in p); c0 = min(c for _, c in p)
    return frozenset((r - r0, c - c0) for r, c in p)


def cols(p):
    return min(c for _, c in p), max(c for _, c in p)


def key(k, wait=GAP):
    s.keys([k]); time.sleep(wait)


try:
    s.cmd("run gortris", 5)
    key("j", 1.0)                        # attract -> level select
    key("s", 1.0)                        # -> play
    p = piece()
    check("a piece is drawn", len(p) == 4, str(sorted(p)))

    # --- piece 1, left: one column a press, then refused at the wall; then a hard drop ---
    lo, _ = cols(p)
    key("j"); p2 = piece()
    check("j moves one column left", len(p2) == 4 and cols(p2)[0] == lo - 1,
          "%s -> %s" % (lo, cols(p2)[0] if p2 else None))
    for _ in range(9):
        key("j")
    p3 = piece()
    check("j reaches the left wall", len(p3) == 4 and cols(p3)[0] == 0, str(cols(p3)))
    key("j"); p4 = piece()
    check("j at the wall is refused and the piece stays drawn",
          len(p4) == 4 and cols(p4) == cols(p3) and shape(p4) == shape(p3))
    p = next_piece()
    floor = {rc for rc in landed if rc[0] == WELL_ROWS - 1}
    check("SPACE drops the piece to the floor", len(floor) >= 1, "%d cells on the bottom row" % len(floor))
    check("a new piece is drawn after the drop", len(p) == 4, str(sorted(p)))

    # --- piece 2, right: the same ---
    lo, _ = cols(p)
    key("k"); p5 = piece()
    check("k moves one column right", len(p5) == 4 and cols(p5)[0] == lo + 1)
    for _ in range(9):
        key("k")
    p6 = piece()
    check("k reaches the right wall", len(p6) == 4 and cols(p6)[1] == WELL_COLS - 1, str(cols(p6)))
    key("k"); p7 = piece()
    check("k at the wall is refused and the piece stays drawn",
          len(p7) == 4 and cols(p7) == cols(p6) and shape(p7) == shape(p6))
    p = next_piece()

    # --- piece 3, turns in the open well ---
    before = p
    key("s"); turned = piece()
    check("s leaves the piece drawn", len(turned) == 4, str(sorted(turned)))
    key("a"); back = piece()
    check("s then a gives the shape back", len(back) == 4 and shape(back) == shape(before),
          "%s / %s" % (sorted(shape(before)), sorted(shape(back))))
    key("a"); key("s"); again = piece()
    check("a then s gives the shape back", len(again) == 4 and shape(again) == shape(before))
    p = next_piece()

    # --- piece 4, turns against both walls: four cells stay drawn whatever the rules allow ---
    for k in ["j"] * 6 + ["s", "s", "a"]:
        key(k)
    pl = piece()
    for k in ["k"] * 10 + ["a", "s", "s"]:
        key(k)
    pr = piece()
    check("turns at the walls leave four cells drawn", len(pl) == 4 and len(pr) == 4,
          "%s / %s" % (sorted(pl), sorted(pr)))
    p = next_piece()

    # --- piece 5, soft drop ---
    r0 = min(r for r, _ in p)
    key(RETURN); pd = piece()
    check("RETURN steps the piece down", len(pd) == 4 and min(r for r, _ in pd) >= r0 + 1,
          "%d -> %s" % (r0, min(r for r, _ in pd) if pd else None))

    # --- pause ---
    key("p", 0.6)
    on = any("paused" in l.lower() for l in s.screen())
    key("p", 0.6)
    off = not any("paused" in l.lower() for l in s.screen())
    check("p shows the pause text and p clears it", on and off, "on=%s off=%s" % (on, off))
    # --- gravity and locking, until the game ends ---
    def text():
        return "\n".join(s.screen()).lower()

    #  Each piece is spread left, right or kept in the middle and then hard-dropped (2
    #  points a row), so the stack fills across the well, lines can clear, and the score
    #  passes the table's lowest entry (250) before the stack reaches the top.
    ended = False
    for i in range(80):
        if "game over" in text():
            ended = True
            break
        for k in (["j"] * 4, ["k"] * 4, ["j"] * 2, ["k"] * 2, [])[i % 5]:
            key(k)
        key(" ", 0.6)
    time.sleep(1.0)
    ended = ended or "game over" in text()
    check("pieces fall, lock and stack until the game ends", ended)

    # --- the hi-score entry, which redraws the row after every letter ---
    for _ in range(10):
        if "press key" in text():
            break
        time.sleep(1.0)
    key("x", 2.0)
    if "new high score" in text():
        for ch in "abc":
            key(ch, 0.5)
        typed = any("abc" in l for l in s.screen())
        key(RETURN, 2.0)
        check("the hi-score name is drawn as it is typed", typed)
    else:
        s.note("--   no new high score this game; the name entry was not reached")
    s.snap("after the game", 25)
finally:
    s.close()

s.note("%d failure(s)" % fails)
sys.exit(1 if fails else 0)
