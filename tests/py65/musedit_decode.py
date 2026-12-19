"""py65: musedit's command decoder (muLnDec) agrees with the format's decoder.

`musedit` draws every command pair it reads through muLnDec, and the `C` prompt
opens on what it says. An option in the $01 family is routed by its low bits, so
REL (`aaaa1000`) and DCY (`aaaa0000`) differ only in bit 3: the decoder must test
that bit or a REL pair reads back as DCY, and editing it rewrites the pair as DCY.

This runs the ASSEMBLED muLnDec under py65 over every option of the $01 family,
the exact command bytes and the packed-operand commands, and compares the name
with tools/gen-mus.py's decoder. REL and DCY values are compared with the high
nibble too.

Usage: python tests/py65/musedit_decode.py [root]
"""
import importlib.util
import os
import sys

from py65.devices.mpu6502 import MPU

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BIN = os.path.join(ROOT, "tasks-out", "musedit.bin")
GEN = os.path.join(ROOT, "tools", "gen-mus.py")
MNEMS = os.path.join(ROOT, "assets", "ui", "musedit-mnems.txt")

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
    if not cond:
        fails += 1


def find(code, pred):
    hits = [i for i in range(len(code) - 8) if pred(code, i)]
    if len(hits) != 1:
        raise SystemExit("musedit_decode: %d candidates for a signature, expected one" % len(hits))
    return hits[0]


def load_editor():
    raw = open(BIN, "rb").read()
    origin = raw[3] | raw[4] << 8
    size = raw[5] | raw[6] << 8
    if len(raw) < 256 + size:
        raise SystemExit("musedit_decode: %s is shorter than its header says" % BIN)
    code = raw[256:256 + size]

    # muLnDec opens lda muScmd / and #$07 / cmp #$06 / beq ...
    i = find(code, lambda c, i: c[i] == 0xA5
             and c[i + 2:i + 7] == bytes([0x29, 0x07, 0xC9, 0x06, 0xF0]))
    mu_scmd, entry = code[i + 1], origin + 256 + i

    # muDecOpt opens lda muSopt / and #$07 / cmp #$03 / bne ...
    i = find(code, lambda c, i: c[i] == 0xA5
             and c[i + 2:i + 7] == bytes([0x29, 0x07, 0xC9, 0x03, 0xD0]))
    mu_sopt = code[i + 1]

    # moNibV: sta muLnVLo / lda #0 / sta muLnVHi / lda muTmpH / rts
    i = find(code, lambda c, i: c[i] == 0x85
             and c[i + 2:i + 4] == bytes([0xA9, 0x00])
             and c[i + 4] == 0x85 and c[i + 6] == 0xA5 and c[i + 8] == 0x60)
    mu_lo, mu_hi = code[i + 1], code[i + 5]

    mpu = MPU()
    for a, b in enumerate(code):
        mpu.memory[origin + 256 + a] = b
    return mpu, entry, mu_scmd, mu_sopt, mu_lo, mu_hi


mpu, entry, mu_scmd, mu_sopt, mu_lo, mu_hi = load_editor()

spec = importlib.util.spec_from_file_location("gen_mus", GEN)
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

names = {}
for line in open(MNEMS, encoding="utf-8"):
    s = line.split("//")[0].strip()
    if s.startswith("MU_MN_") and '"' in s:
        names[len(names) + 1] = s.split('"')[1]

SENTINEL = 0x1FFF


def decode(cmd, opt):
    mpu.memory[mu_scmd] = cmd
    mpu.memory[mu_sopt] = opt
    mpu.sp = 0xFD
    mpu.memory[0x01FE] = (SENTINEL - 1) & 0xFF
    mpu.memory[0x01FF] = (SENTINEL - 1) >> 8
    mpu.pc = entry
    for _ in range(4000):
        mpu.step()
        if mpu.pc == SENTINEL:
            break
    else:
        raise SystemExit("musedit_decode: no return for %02X %02X" % (cmd, opt))
    return mpu.a, mpu.memory[mu_lo] | (mpu.memory[mu_hi] << 8)


def editor_name(i):
    return names.get(i, "HIDDEN") if i else "HIDDEN"


# 1. The whole $01 family: every option, against gen-mus's decoder.
bad = []
rel_ok = dcy_ok = 0
for opt in range(256):
    gname, _text = gen.decode_pair(0x01, opt)
    i, val = decode(0x01, opt)
    if gname not in ("?", "JIF") and gname != editor_name(i):
        bad.append("%02X: editor %s, gen %s" % (opt, editor_name(i), gname))
    if gname == "REL":
        rel_ok += 1
        if editor_name(i) != "REL" or val != (opt >> 4):
            bad.append("%02X: REL decoded as %s %d" % (opt, editor_name(i), val))
    if gname == "DCY":
        dcy_ok += 1
        if editor_name(i) != "DCY" or val != (opt >> 4):
            bad.append("%02X: DCY decoded as %s %d" % (opt, editor_name(i), val))
check("$01 family: all 256 options match gen-mus, %d REL and %d DCY values exact" % (rel_ok, dcy_ok),
      not bad and rel_ok == 16 and dcy_ok == 16, "; ".join(bad[:5]))

# 2. The exact-command bytes (TEM, F-C, UTL, ...): every option.
bad = []
for cmd in gen.EXACT:
    for opt in range(256):
        gname, _text = gen.decode_pair(cmd, opt)
        i, _val = decode(cmd, opt)
        if gname not in ("?", "JIF") and gname != editor_name(i):
            bad.append("%02X %02X: editor %s, gen %s" % (cmd, opt, editor_name(i), gname))
check("exact commands: all %d command bytes x 256 options match gen-mus" % len(gen.EXACT),
      not bad, "; ".join(bad[:5]))

# 3. The packed-operand commands: P-W ($02), DTN ($0A) and POR ($03), every
# high-nibble variant and option.
bad = []
for low in (0x02, 0x0A, 0x03):
    for hi in range(16):
        cmd = (hi << 4) | low
        for opt in (0x00, 0x5A, 0xFF):
            gname, _text = gen.decode_pair(cmd, opt)
            i, _val = decode(cmd, opt)
            if gname not in ("?", "JIF") and gname != editor_name(i):
                bad.append("%02X %02X: editor %s, gen %s" % (cmd, opt, editor_name(i), gname))
check("packed commands: P-W, DTN and POR across every high nibble", not bad, "; ".join(bad[:5]))

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
