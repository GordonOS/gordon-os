"""py65: the command picker's pointer hit test and click edge (musedit, CMD overlay).

`musedit`'s command list is worked by the keyboard and the pointer: the mnemonic step
samples the pointer once per displayed frame, moves the reversed selection bar to the
entry under it when the pointer changes entry, and takes that entry on a left-button
press edge (`mqPtrIdOv`, `mqPtrPollOv` in the CMD overlay). This runs the ASSEMBLED
routines, relocated at a pool page with the CMD overlay in the window, with muSample
replaced by an RTS so the test sets MU_POS and MU_BTN itself:

* every one of the 49 entries answers its own id from its first cell, its mnemonic cell
  and its last cell, in all three columns;
* a cell on the border, in a gap between columns, above or below the list, right of the
  last column, and the two slots past `AUX` answer 0;
* the first sample in a list only records the entry under the pointer (MU_POP_HOV), so
  a pointer resting over the list does not move the selection the cursor keys chose;
* a change of entry answers 1 with that id, and the same entry again answers 0;
* a press edge answers 2 with the id and latches MU_PREVLEFT; a held button answers 0;
  a press off the list answers 0 and still latches, so it cannot fire twice.

Usage: python tests/py65/musedit_picker_mouse.py [root]
"""
import os
import sys

from py65.devices.mpu6502 import MPU

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65overlay import ORIGIN_PAGE, TaskFile  # noqa: E402

TF = TaskFile(ROOT, "musedit", "musedit")

MU_POS, MU_FRAME, MU_BTN, MU_POP_HOV = 25, 38, 39, 173
DATA_PTR = 0xF1
FRAME_COUNT = 0xCFFF
MU_PREV_LEFT = 0x73             # muPrevLeft = MU_ZP_BASE + 104
BASE_PAGE = 0x60
PAGE = BASE_PAGE << 8
INST = 0x0A00
SENTINEL = 0x1FFF

POP_T, POP_L, POP_FIELD, POP_ROWS = 2, 4, 6, 17
POP_X = (6, 17, 28)

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


# --- place the code and the CMD overlay, relocated like the loader does ---
delta = BASE_PAGE - ORIGIN_PAGE
raw = TF.data[256:256 + TF.code]
code = bytearray(raw)
for o in TF.fixups:
    code[o] = (code[o] + delta) & 0xFF

base_ov = TF.expected(2, 0)
ov = bytearray(TF.expected(2, delta))

mpu = MPU()
for i, b in enumerate(code):
    mpu.memory[PAGE + i] = b
WIN = PAGE + TF.win_off
for i, b in enumerate(ov):
    mpu.memory[WIN + i] = b


def one_hit(where, pat):
    hits = [i for i in range(len(where) - len(pat)) if where[i:i + len(pat)] == pat]
    return hits


# mqPtrPollOv opens lda frameCount / ldy #MU_FRAME / cmp (dataPtr),y / beq ... / sta (dataPtr),y
poll_hits = one_hit(base_ov, bytes([0xAD, 0xFF, 0xCF, 0xA0, MU_FRAME, 0xD1, 0xF1, 0xF0]))
# mqPtrIdOv opens ldy #MU_POS+2 / lda (dataPtr),y / lsr x3 / sec / sbc #MU_POP_T+1 / cmp #MU_POP_ROWS / bcs
id_hits = one_hit(base_ov, bytes.fromhex("A01BB1F14A4A4A38E903C911B0"))
# muSample opens lda #8 / sta muFoldN / jsr muReadFold / dec muFoldN / bne
ms_hits = [i for i in range(len(raw) - 12)
           if raw[i:i + 3] == bytes([0xA9, 8, 0x8D]) and raw[i + 5] == 0x20
           and raw[i + 8] == 0xCE and raw[i + 9] == raw[i + 3]
           and raw[i + 10] == raw[i + 4] and raw[i + 11] == 0xD0]
check("the picker's pointer routines are in the CMD overlay, one each",
      len(poll_hits) == 1 and len(id_hits) == 1, "%r %r" % (poll_hits, id_hits))
check("muSample is one routine in the resident code", len(ms_hits) == 1, repr(ms_hits))
POLL = WIN + poll_hits[0]
ID = WIN + id_hits[0]
mpu.memory[PAGE + ms_hits[0]] = 0x60        # RTS: MU_POS and MU_BTN are the test's to set

mpu.memory[DATA_PTR] = INST & 0xFF
mpu.memory[DATA_PTR + 1] = INST >> 8


def inst(off, val):
    mpu.memory[INST + off] = val


def pos(x, y):
    mpu.memory[INST + MU_POS] = x & 0xFF
    mpu.memory[INST + MU_POS + 1] = x >> 8
    mpu.memory[INST + MU_POS + 2] = y & 0xFF
    mpu.memory[INST + MU_POS + 3] = y >> 8


def call(addr):
    mpu.sp = 0xFD
    mpu.memory[0x1FE] = (SENTINEL - 1) & 0xFF
    mpu.memory[0x1FF] = (SENTINEL - 1) >> 8
    mpu.pc, mpu.a, mpu.p = addr, 0, 0x24
    for _ in range(20000):
        mpu.step()
        if mpu.pc == SENTINEL:
            return mpu.p & 1, mpu.a, mpu.x
    raise SystemExit("musedit_picker_mouse: $%04X did not return" % addr)


def cell_px(col, row):
    return col * 8 + 7, row * 8 + 7


# --- every entry answers its own id from the field's first, second and last cell ---
bad = []
for i in range(1, 50):
    col, row = (i - 1) // POP_ROWS, (i - 1) % POP_ROWS
    for cell in (POP_X[col], POP_X[col] + 1, POP_X[col] + POP_FIELD - 1):
        pos(*cell_px(cell, POP_T + 1 + row))
        _, a, _ = call(ID)
        if a != i:
            bad.append("id %d at cell %d: got %d" % (i, cell, a))
check("all 49 entries answer their id from their field's cells", not bad, "; ".join(bad[:4]))

# --- nothing outside a field answers anything ---
outside = [
    ("the left border", POP_L, 5),
    ("the gap between columns 0 and 1", 12, 5),
    ("the far side of that gap", 16, 5),
    ("the gap between columns 1 and 2", 23, 5),
    ("the far side of that gap", 27, 5),
    ("right of the last column", 34, 5),
    ("the top border row", 7, POP_T),
    ("the bottom border row", 7, POP_T + 1 + POP_ROWS),
    ("the first empty slot past AUX", POP_X[2], POP_T + 1 + 15),
    ("the second empty slot past AUX", POP_X[2], POP_T + 1 + 16),
]
bad = []
for name, cell, row in outside:
    pos(*cell_px(cell, row))
    _, a, _ = call(ID)
    if a != 0:
        bad.append("%s answered %d" % (name, a))
check("border, gap and past-AUX cells answer 0", not bad, "; ".join(bad))

# --- the poll: frame-gated, primed on the first sample, hover on a change ---
inst(MU_BTN, 0xFF)
mpu.memory[MU_PREV_LEFT] = 0
inst(MU_POP_HOV, 0xFF)
mpu.memory[FRAME_COUNT] = 5
inst(MU_FRAME, 5)
pos(*cell_px(POP_X[1] + 1, POP_T + 1 + 2))          # entry 20, TPS
_, a, x = call(POLL)
check("no new displayed frame: 0 and MU_POP_HOV untouched", a == 0 and
      mpu.memory[INST + MU_POP_HOV] == 0xFF, "A=%d hov=%d" % (a, mpu.memory[INST + MU_POP_HOV]))

mpu.memory[FRAME_COUNT] = 6
_, a, x = call(POLL)
check("the first sample in a list only records the entry: 0, MU_POP_HOV = 20",
      a == 0 and mpu.memory[INST + MU_POP_HOV] == 20,
      "A=%d hov=%d" % (a, mpu.memory[INST + MU_POP_HOV]))

mpu.memory[FRAME_COUNT] = 7
_, a, x = call(POLL)
check("the same entry on the next frame: 0", a == 0, "A=%d" % a)

inst(MU_POP_HOV, 20)
pos(*cell_px(POP_X[0] + 1, POP_T + 1 + 6))          # entry 7, TAL
mpu.memory[FRAME_COUNT] = 8
_, a, x = call(POLL)
check("a move to another entry: 1, X = 7, MU_POP_HOV = 7",
      a == 1 and x == 7 and mpu.memory[INST + MU_POP_HOV] == 7,
      "A=%d X=%d hov=%d" % (a, x, mpu.memory[INST + MU_POP_HOV]))

# --- the click edge ---
mpu.memory[MU_PREV_LEFT] = 0
pos(*cell_px(POP_X[1] + 1, POP_T + 1 + 12))         # entry 30, REL
inst(MU_BTN, 0xEF)                                  # PA4 low: the left button is down
mpu.memory[FRAME_COUNT] = 9
_, a, x = call(POLL)
check("a press on an entry: 2, X = 30, MU_PREVLEFT latched, MU_POP_HOV = 30",
      a == 2 and x == 30 and mpu.memory[MU_PREV_LEFT] == 1
      and mpu.memory[INST + MU_POP_HOV] == 30,
      "A=%d X=%d prev=%d" % (a, x, mpu.memory[MU_PREV_LEFT]))

pos(*cell_px(POP_X[2] + 1, POP_T + 1 + 1))          # move while held (entry 36)
mpu.memory[FRAME_COUNT] = 10
_, a, x = call(POLL)
check("held: 0, no hover and no second click", a == 0 and
      mpu.memory[INST + MU_POP_HOV] == 30,
      "A=%d X=%d hov=%d" % (a, x, mpu.memory[INST + MU_POP_HOV]))

inst(MU_BTN, 0xFF)                                  # released
mpu.memory[FRAME_COUNT] = 11
_, a, x = call(POLL)
check("release clears MU_PREVLEFT and the hover then moves to entry 36",
      mpu.memory[MU_PREV_LEFT] == 0 and a == 1 and x == 36,
      "A=%d X=%d prev=%d" % (a, x, mpu.memory[MU_PREV_LEFT]))

pos(*cell_px(POP_L, 5))                             # the border: off the list
inst(MU_BTN, 0xEF)
mpu.memory[FRAME_COUNT] = 12
_, a, x = call(POLL)
check("a press off the list: 0, still latched, MU_POP_HOV = 0",
      a == 0 and mpu.memory[MU_PREV_LEFT] == 1 and mpu.memory[INST + MU_POP_HOV] == 0,
      "A=%d X=%d hov=%d" % (a, x, mpu.memory[INST + MU_POP_HOV]))

print("musedit picker mouse: %s" % ("FAILED" if fails else "OK"))
sys.exit(1 if fails else 0)
