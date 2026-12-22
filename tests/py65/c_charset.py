"""py65: the C runtime's ASCII <-> screen-code table (src/clib/charset.s).

The two converters are executed from the relocated stdio.lib image:

* ASCII $20-$7F maps to the screen code the keyboard and the seed script use, and
  the characters with no glyph on the machine (`~`, backtick, DEL) map to the
  substitute '?' ($3F);
* the reverse direction takes the first table match, so $3F maps back to '?' and
  every supported character round-trips;
* the mapping agrees with tools/reufs.py's encode_name for every character a file
  name may hold, and with the kernel's own keyboard scan tables for the shifted
  and unshifted letter/punctuation keys;
* anything outside printable ASCII maps to the substitute.

Usage: python tests/py65/c_charset.py [root]
"""
import os
import re
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask, STDIO_PAGE  # noqa: E402
import reufs  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def labels(path):
    out = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"al ([0-9A-Fa-f]+) \.(\S+)", line.strip())
            if m:
                out[m.group(2)] = int(m.group(1), 16)
    return out


lane = 0x0300
EXTRA = {0x40: 0xDE, 0x5B: 0x1B, 0x5C: 0xA0, 0x5D: 0x1D, 0x5E: 0x1E, 0x5F: 0x60,
         0x60: 0x3F, 0x7B: 0x74, 0x7C: 0x5D, 0x7D: 0x6A, 0x7E: 0x3F, 0x7F: 0x3F}


def ref_screen(c):
    if not 0x20 <= c < 0x80:
        return 0x3F
    if 0x61 <= c <= 0x7A:
        return c - 0x60
    return EXTRA.get(c, c)


t = CTask(ROOT, "hello", page=0x60, slot=1, is_com=True)
sbin = open(os.path.join(ROOT, "tasks-out", "stdio.bin"), "rb").read()
sorigin = struct.unpack_from("<H", sbin, 3)[0]
lbl = labels(os.path.join(ROOT, "tasks-out", "stdio.lbl"))
delta = (STDIO_PAGE << 8) - (((sorigin >> 8) + 1) << 8)  # the body links at origin + 256
to_screen = delta + lbl["_gos_to_screen"]
to_ascii = delta + lbl["_gos_to_ascii"]


def call(addr, a):
    mpu, mem = t.mpu, t.mem
    mpu.a = a
    sp = 0xF7
    ret = lane - 1
    mem[0x100 + sp] = ret >> 8
    mem[0x100 + ((sp - 1) & 0xFF)] = ret & 0xFF
    mpu.sp = (sp - 2) & 0xFF
    mpu.pc = addr
    for _ in range(10000):
        if mpu.pc == lane and mpu.sp == sp:
            return mpu.a
        mpu.step()
    raise RuntimeError("helper at $%04X did not return" % addr)


bad = [(c, call(to_screen, c)) for c in range(256) if call(to_screen, c) != ref_screen(c)]
check("gos_to_screen: every byte maps as the keyboard/seed script do", not bad, bad[:8])
check("gos_to_screen: '~', backtick and DEL map to the '?' substitute",
      call(to_screen, 0x7E) == 0x3F and call(to_screen, 0x60) == 0x3F and
      call(to_screen, 0x7F) == 0x3F,
      "%02X %02X %02X" % (call(to_screen, 0x7E), call(to_screen, 0x60), call(to_screen, 0x7F)))

bad = []
for c in range(0x20, 0x7F):
    sc = ref_screen(c)
    want = 0x3F if sc == 0x3F else c
    got = call(to_ascii, sc)
    if got != want:
        bad.append((c, sc, got, want))
check("gos_to_ascii: supported characters round-trip; $3F maps to '?'",
      not bad and call(to_ascii, 0x3F) == 0x3F and call(to_ascii, 0x00) == 0, bad[:8])

bad = [(ch, reufs.encode_name(ch)[0], call(to_screen, ord(ch)))
       for ch in reufs.NAME_CHARS
       if call(to_screen, ord(ch)) != reufs.encode_name(ch)[0]]
check("the seed script's encode_name agrees for every name character", not bad, bad[:8])

# --- the kernel's own keyboard tables agree --------------------------------------
text = open(os.path.join(ROOT, "src", "kernel", "keyboard.inc"), encoding="utf-8").read()


def table(name):
    m = re.search(r"^%s:\n(.*?)\n\n" % name, text, re.S | re.M)
    assert m, name
    return [int(x, 16) for x in re.findall(r"\$([0-9A-Fa-f]{2})", m.group(1))]


unshifted, shifted = table("keyTable"), table("keyTableShift")
bad = []
for code in unshifted:
    if 0x01 <= code <= 0x1A and call(to_ascii, code) != ord("a") + code - 1:
        bad.append((code, call(to_ascii, code)))
check("unshifted letter keys ($01-$1A) convert to a-z", not bad, bad[:8])
bad = []
for code in shifted:
    if 0x20 <= code <= 0x7E:
        ch = call(to_ascii, code)
        if call(to_screen, ch) != code:
            bad.append((code, ch, call(to_screen, ch)))
check("every shifted printable key code round-trips through to_ascii/to_screen",
      not bad, bad[:8])

print("FAILS:", fails)
sys.exit(1 if fails else 0)
