"""py65: GordonChess (grchess.tsk) - custom glyph board, menus, mouse and AI.

The task runs from its built binary with the kernel calls it uses served by
Python traps: the text layer (kPrintCharAt/kPrintGlyphAt/kSetTextColor/
kClearScreen), the 1351 mouse, sprite pointer, keyboard and the per-task REU
workspace DMA (undo ring).  The test checks the rendered 40x25 cell grid, menu
flow, keyboard and mouse play, the pointer sprite and a Very Easy AI reply.

Usage: python tests/py65/grchess.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask, KARG, KPTR  # noqa: E402
from py65prolog import from_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def install_reu(t, store):
    """Serve the resident kReuToC64/kReuFromC64 entries with a sparse REU dict."""
    def to_c64():
        dest = t._rd(KPTR)
        addr = t._rd(KARG) | (t.mem[KARG + 2] << 16)
        length = t._rd(KARG + 3)
        for i in range(length):
            t.mem[(dest + i) & 0xFFFF] = store.get(addr + i, 0)
        t._clobber(kptr=True)
        t._rts()

    def from_c64():
        src = t._rd(KPTR)
        addr = t._rd(KARG) | (t.mem[KARG + 2] << 16)
        length = t._rd(KARG + 3)
        for i in range(length):
            store[addr + i] = t.mem[(src + i) & 0xFFFF]
        t._clobber(kptr=True)
        t._rts()

    t.traps[t.jt["kReuToC64"]] = to_c64
    t.traps[t.jt["kReuFromC64"]] = from_c64


def install_mouse(t, events):
    """Scripted 1351 reads: events = [(dx, dy, raw_buttons), ...] consumed per READ."""
    def mouse():
        op = t.mpu.a
        t._clobber()
        if op == 0:
            dx, dy, buttons = events.pop(0) if events else (0, 0, 0xFF)
            t.mem[KARG] = 100
            t.mem[KARG + 1] = 100
            t.mem[KARG + 2] = dx & 0xFF
            t.mem[KARG + 3] = dy & 0xFF
            t.mpu.a = buttons
        else:
            t.mpu.a = 0
        t._cflag(0)
        t._rts()

    t.traps[t.jt["kMouseCall"]] = mouse


def run_task(keys=(), events=(), limit=1500000):
    store = {}
    t = CTask(ROOT, "grchess", page=0x60, slot=1, is_com=False, frame_clock=True)
    t.enable_overlays("grchess")
    install_reu(t, store)
    install_mouse(t, list(events))
    t.keys = list(keys)
    try:
        t.run(limit=limit)
    except RuntimeError as exc:
        if "still running after" not in str(exc):
            raise
    return t, store


def log_lines(t):
    out = []
    for row in range(1, 24):
        text = ""
        for col in range(34, 40):
            code = t.cell_chars[row][col]
            if code is None:
                text += " "
            else:
                ch = from_screen(code)
                text += ch if isinstance(ch, str) and 32 <= ord(ch) < 127 else " "
        if text.strip():
            out.append((row, text.rstrip()))
    return out


def glyph_count(t):
    return sum(1 for row in t.cell_glyphs for g in row if g is not None)


# --- 1. welcome, menu and keyboard two-human play --------------------------------
# A dismisses welcome; A is the mainLoop pre-poll; DOWN + RETURN picks
# "2 Human players"; white E2-E4; A pre-poll; black E7-E5.
keys = [0x41, 0x41, 0x84, 0x81,
        0x85, 0x81, 0x85, 0x85, 0x81,
        0x41,
        0x84, 0x81, 0x84, 0x84, 0x81]
t, reu = run_task(keys=keys, limit=1800000)
def row_text(t, row):
    out = ""
    for col in range(40):
        code = t.cell_chars[row][col]
        if code is None:
            out += " "
        else:
            ch = from_screen(code)
            out += ch if isinstance(ch, str) and 32 <= ord(ch) < 127 else " "
    return out


row0 = row_text(t, 0)
check("grchess renders the board as custom glyph cells",
      glyph_count(t) > 800 and all(ch in row0 for ch in "ABCDEFGH"),
      (glyph_count(t), row0))
lines = log_lines(t)
check("grchess keyboard two-human game logs E2-E4 and E7-E5",
      lines[-2:] == [(21, "E2-E4"), (22, "E7-E5")], lines)
check("grchess uses the REU workspace for the undo ring",
      any(reu.values()) and len(reu) >= 16, len(reu))
check("grchess loads the pointer sprite and enables its two slots",
      ("kSpriteSheet", 0, bytes([0x10, 0x0F, 0x09, 0x0E, 0x14, 0x05, 0x12, 0x2E,
                                 0x13, 0x10, 0x12])) in t.sprite_calls and
      ("kSpriteFrame", 0, 0) in t.sprite_calls and
      ("kSpriteFrame", 1, 1) in t.sprite_calls and
      ("kSpriteReg", 32, 3) in t.sprite_calls,
      t.sprite_calls[:20])
check("grchess draws the pointer at the board-window offset",
      ("kSpritePos", 0, 24 + 152, 50 + 116) in t.sprite_calls and
      ("kSpritePos", 1, 24 + 152, 50 + 116) in t.sprite_calls,
      [c for c in t.sprite_calls if c[0] == "kSpritePos"][:4])

# --- 2. mouse play: move to e2, click, move to e4, click ------------------------
# 48 px is two 24 px board rows: pointer starts on e4 (px 152,116), moves
# down to e2 (py 164), clicks, then moves back up to e4 and clicks.
events = [(0, -48, 0xFF), (0, 0, 0xEF), (0, 0, 0xFF),
          (0, 48, 0xFF), (0, 0, 0xEF), (0, 0, 0xFF)]
t, reu = run_task(keys=[0x41, 0x41, 0x84, 0x81], events=events, limit=1800000)
lines = log_lines(t)
check("grchess mouse click-drag plays E2-E4", lines[-1:] == [(22, "E2-E4")], lines)
pos = [c for c in t.sprite_calls if c[0] == "kSpritePos"]
check("grchess pointer sprite follows the mouse across squares",
      ("kSpritePos", 0, 176, 214) in pos and ("kSpritePos", 1, 176, 214) in pos and
      ("kSpritePos", 0, 176, 166) in pos and ("kSpritePos", 1, 176, 166) in pos,
      pos[:12])

# --- 3. human vs Very Easy AI: one move each ------------------------------------
# welcome; pre-poll; main menu Return (1 player); colour Return (White);
# skill Return (Very Easy); white E2-E4 via keys.
keys = [0x41, 0x41, 0x81, 0x81, 0x81,
        0x85, 0x81, 0x85, 0x85, 0x81]
t, reu = run_task(keys=keys, limit=8000000)
lines = log_lines(t)
check("grchess Very Easy AI replies to E2-E4 with D7-D5",
      len(lines) >= 2 and lines[-2:] == [(21, "E2-E4"), (22, "D7-D5")], lines)

# --- 4. mouse hover selects a menu row -----------------------------------------
# Dismiss welcome (A) and let the mainLoop pre-poll consume A, then move the
# pointer up 24 px from row 14 to row 11, the "2 Human players" item row.
t, _ = run_task(keys=[0x41, 0x41], events=[(0, 24, 0xFF)], limit=2000000)
row10 = row_text(t, 10)
row11 = row_text(t, 11)
check("grchess mouse hover moves the menu selection marker",
      '>' not in row10 and '>' in row11 and '2 Human players' in row11,
      (row10, row11))

# --- 5. right mouse button acts like STOP and opens the menu -------------------
# Reuse the keyboard two-human sequence to reach a live board, then press the
# right button (bit 0 low: 0xFE).
keys = [0x41, 0x41, 0x84, 0x81,
        0x85, 0x81, 0x85, 0x85, 0x81,
        0x41,
        0x84, 0x81, 0x84, 0x84, 0x81]
t, _ = run_task(keys=keys, events=[(0, 0, 0xFE)], limit=3000000)
row13 = row_text(t, 13)
row14 = row_text(t, 14)
check("grchess right mouse button opens the active-game menu",
      "Quit Game" in row13 and "Resume Game" in row14, (row13, row14))

# --- 6. confirmed Quit exits on the first attempt ------------------------------
# M opens the active-game menu from the board; DOWN x3 selects "Quit Game",
# RETURN opens the confirmation and RETURN accepts "Absolutely!".
quit_keys = keys + [0x4D, 0x84, 0x84, 0x84, 0x81, 0x81]
t, _ = run_task(keys=quit_keys, limit=3000000)
check("grchess confirmed Quit exits the task on the first attempt", t.exited, t.exited)

# --- 7. escaping during the AI turn resumes with the AI still playing ----------
# Human Black vs AI White, Very Easy.  White's opening book move and Black's
# E7-E5 are followed by STOP during White's search, then Resume.  The resumed
# turn must be the AI's (not the human's) and must produce a third move.
keys = [0x41, 0x41, 0x81, 0x84, 0x81, 0x81,    # welcome; 1 player; Play Black; Very Easy
        0x41,
        0x84, 0x81, 0x84, 0x84, 0x81,          # pre-poll; Black E7-E5
        0x41,
        0x83,                                  # pre-poll; STOP during AI search
        0x41,
        0x84, 0x84, 0x84, 0x84, 0x81]          # pre-poll; Resume Game
t, _ = run_task(keys=keys, limit=10000000)
lines = log_lines(t)
check("grchess escape during AI turn resumes with an AI move",
      len(lines) >= 3 and lines[0][0] == 20 and lines[-1][0] == 22 and
      lines[-2][1] == "E7-E5" and lines[-1][1] != "E7-E5",
      lines)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
