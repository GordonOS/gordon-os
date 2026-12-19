"""py65: the TPS and RTP operands read and write as semitone counts (musedit).

The two transposes are packed fields, not counts (TPS counts its octaves down from
seven upward and from zero downward; RTP offsets both fields). musedit shows and
types the interval they mean -- `TPS 2` is two semitones up, `RTP -4` is four down
-- and packs it back for the file. This runs the ASSEMBLED routines, relocated at a
pool page with the CMD overlay in the window:

* muTrDec (resident) answers the magnitude and the sign of every one of the 256
  raw operands, for both mnemonics;
* mqTransEncOv (CMD overlay) packs every magnitude the prompt can hold, both signs,
  for both mnemonics, into a byte that fits the field;
* pack and unpack are inverses over the whole range, so opening a line and taking
  it writes the pair it came from;
* the manual's worked numbers: `TPS 46` is +2, `TPS 12` is +12, `RTP 115` is +3,
  `RTP 67` is -3 and `RTP 91` is the zero.

Usage: python tests/py65/musedit_transpose.py [root]
"""
import os
import sys

from py65.devices.mpu6502 import MPU

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65overlay import ORIGIN_PAGE, TaskFile  # noqa: E402

TF = TaskFile(ROOT, "musedit", "musedit")

MU_OBJNEG = 174                 # MU_POP_HOV+1: the prompt's sign byte in the instance buffer
DATA_PTR = 0xF1
INST = 0x0A00
BASE_PAGE = 0x60
PAGE = BASE_PAGE << 8
SENTINEL = 0x1FFF

MN_TPS, MN_RTP = 20, 12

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


def hit(where, pat):
    """Every offset where pat matches; None in the pattern matches any byte."""
    return [i for i in range(len(where) - len(pat))
            if all(p is None or where[i + k] == p for k, p in enumerate(pat))]


# muTrDec: cpx #5 / beq / sta muTmp / lsr / and #$07 / tay / lda #84 / bcc / lda #-11
dec_sig = [0xE0, 0x05, 0xF0, None, 0x85, None, 0x4A, 0x29, 0x07, 0xA8, 0xA9, 0x54, 0x90, None, 0xA9, 0xF5]
# mqTransEncOv: lda muObjVal / ldx #0 / sec / inx / sbc #12 / bcs / adc #12 / dex /
#               ldy muObjId / cpy #MU_MN_RTP / beq
enc_sig = [0xA5, None, 0xA2, 0x00, 0x38, 0xE8, 0xE9, 0x0C, 0xB0, None, 0x69, 0x0C, 0xCA,
           0xA4, None, 0xC0, 0x0C, 0xF0]
dec_hits, enc_hits = hit(raw, dec_sig), hit(base_ov, enc_sig)
check("muTrDec is one routine in the resident code", len(dec_hits) == 1, repr(dec_hits))
check("mqTransEncOv is one routine in the CMD overlay", len(enc_hits) == 1, repr(enc_hits))
if len(dec_hits) != 1 or len(enc_hits) != 1:
    print("FAILS: %d" % (fails + 1))
    sys.exit(1)
DEC = PAGE + dec_hits[0]
ENC = WIN + enc_hits[0]

# The ZP cells the test sets come out of the routine's own operands: `lda muObjVal`
# and `ldy muObjId` are in the signature above, and muObjValHi is the store the
# packer finishes with (sta muObjVal / lda #0 / sta muObjValHi / rts).
MU_OBJVAL = base_ov[enc_hits[0] + 1]
MU_OBJID = base_ov[enc_hits[0] + 14]
hi_hits = [i for i in range(len(base_ov) - 6)
           if base_ov[i] == 0x85 and base_ov[i + 1] == MU_OBJVAL
           and base_ov[i + 2:i + 5] == bytes([0xA9, 0x00, 0x85]) and base_ov[i + 6] == 0x60]
hi_cells = sorted({base_ov[i + 5] for i in hi_hits})
check("the packer's zero-high store names one muObjValHi cell", len(hi_cells) == 1, repr(hi_hits))
MU_OBJVALHI = hi_cells[0] if hi_cells else 0

mpu.memory[DATA_PTR] = INST & 0xFF
mpu.memory[DATA_PTR + 1] = INST >> 8


def call(addr, a=0, x=0):
    mpu.sp = 0xFD
    mpu.memory[0x1FE] = (SENTINEL - 1) & 0xFF
    mpu.memory[0x1FF] = (SENTINEL - 1) >> 8
    mpu.pc, mpu.a, mpu.x, mpu.p = addr, a, x, 0x24
    for _ in range(20000):
        mpu.step()
        if mpu.pc == SENTINEL:
            return mpu.a, mpu.p & 1
    raise SystemExit("musedit_transpose: $%04X did not return" % addr)


# --- the model: the player's own decode (sidplay.inc) and its inverse ---
def decode(raw_byte, cls):
    if cls == 4:                                       # TPS
        if raw_byte & 1:
            v = (raw_byte >> 4) - 11 - 12 * ((raw_byte >> 1) & 7)
        else:
            v = 84 + (raw_byte >> 4) - 12 * ((raw_byte >> 1) & 7)
    else:                                              # RTP
        v = 12 * (raw_byte & 7) + (raw_byte >> 3) - 47
    return abs(v), 1 if v < 0 else 0


def encode(mag, neg, cls):
    o, s = divmod(mag, 12)
    if cls == 4:                                       # TPS
        up = 16 * s + 14 - 2 * o
        return 191 - up if neg else up
    if o == 5:                                         # RTP: past 59, o 4 and s 12-20
        o, s = 4, s + 12
    t = 8 * s + o
    return 91 - t if neg else 91 + t


# --- every raw operand decodes to the interval it means ---
bad = []
for cls, name in ((4, "TPS"), (5, "RTP")):
    for r in range(256):
        mag, neg = decode(r, cls)
        a, c = call(DEC, r, cls)
        if a != mag or c != neg:
            bad.append("%s %d: got %d/%d want %d/%d" % (name, r, a, c, mag, neg))
check("muTrDec: all 256 operands, both transposes, magnitude and sign exact",
      not bad, "; ".join(bad[:5]))

# --- every magnitude the prompt can hold packs, both signs ---
RANGE = {4: (95, 95), 5: (68, 47)}
bad = []
for cls, (pmax, nmax) in RANGE.items():
    for neg, top in ((0, pmax), (1, nmax)):
        for mag in range(top + 1):
            mpu.memory[MU_OBJID] = MN_TPS if cls == 4 else MN_RTP
            mpu.memory[MU_OBJVAL] = mag
            mpu.memory[MU_OBJVALHI] = 0
            mpu.memory[INST + MU_OBJNEG] = neg
            call(ENC)
            got = mpu.memory[MU_OBJVAL]
            hi = mpu.memory[MU_OBJVALHI]
            want = encode(mag, neg, cls)
            if got != want or hi != 0 or not 0 <= want <= 255:
                bad.append("%s %s%d: got %d (hi %d) want %d"
                           % ("TPS" if cls == 4 else "RTP", "-" if neg else "+", mag, got, hi, want))
check("mqTransEncOv: every magnitude of both signs packs to its field", not bad, "; ".join(bad[:5]))

# --- and the pair is a round trip: what the prompt opens on, it writes back ---
#  A negative zero packs to the field the player reads as zero (TPS 177, RTP 91),
#  which unpacks unsigned -- there is no negative zero to come back as.
bad = []
for cls, (pmax, nmax) in RANGE.items():
    for neg, top in ((0, pmax), (1, nmax)):
        for mag in range(top + 1):
            mpu.memory[MU_OBJID] = MN_TPS if cls == 4 else MN_RTP
            mpu.memory[MU_OBJVAL] = mag
            mpu.memory[MU_OBJVALHI] = 0
            mpu.memory[INST + MU_OBJNEG] = neg
            call(ENC)
            raw_byte = mpu.memory[MU_OBJVAL]
            a, c = call(DEC, raw_byte, cls)
            if (a, c) != (mag, neg) and not (mag == 0 and a == 0):
                bad.append("%s %s%d -> %d -> %d/%d"
                           % ("TPS" if cls == 4 else "RTP", "-" if neg else "+", mag, raw_byte, a, c))
check("pack and unpack are inverses over every value the prompt accepts",
      not bad, "; ".join(bad[:5]))

# --- the numbers the manual quotes ---
quoted = [
    ("TPS 46 is +2", decode(46, 4), (2, 0)),
    ("TPS 12 is +12", decode(12, 4), (12, 0)),
    ("TPS 179 is -12", decode(179, 4), (12, 1)),
    ("TPS 14 is 0", decode(14, 4), (0, 0)),
    ("TPS 0 is +84", decode(0, 4), (84, 0)),
    ("TPS 176 is +95", decode(176, 4), (95, 0)),
    ("TPS 15 is -95", decode(15, 4), (95, 1)),
    ("TPS 177 is 0", decode(177, 4), (0, 0)),
    ("RTP 115 is +3", decode(115, 5), (3, 0)),
    ("RTP 67 is -3", decode(67, 5), (3, 1)),
    ("RTP 91 is 0", decode(91, 5), (0, 0)),
    ("RTP 107 is +2", decode(107, 5), (2, 0)),
    ("RTP 0 is -47", decode(0, 5), (47, 1)),
    ("RTP 255 is +68", decode(255, 5), (68, 0)),
]
bad = [name for name, got, want in quoted if got != want]
check("the manual's quotable values decode as it says", not bad, "; ".join(bad))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
