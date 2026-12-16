"""py65 test of the prolog task's font switch: the three-byte kernel record only.

The machine's font is a three-byte record of kernel data (`FONT_REC_LO..HI`) naming a
file in the REU filesystem; the blitter reads the glyphs from that file. The task
installs `prolog.fnt` (gordon.fnt with the two glyphs the C64 lacks) by copying three
bytes under sei, saves what it found, puts its own back at every prompt, and restores
the saved record at exit. tools/py65prolog.py serves the record and the filesystem.
What is checked:

* the record at the first prompt is prolog.fnt's, and after `halt.` it is the one the
  session found (gordon.fnt's);
* another task's `setfont` between two prompts is put back at the next prompt;
* a session that starts on prolog.fnt already (a killed session) restores gordon.fnt;
* a missing prolog.fnt: a message, no switch, and the interpreter still runs;
* the session writes no font file: what it writes is prolog.db, the clauses' store.

Usage: python tests/py65/prolog_font.py [root]
"""
import hashlib
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, to_screen  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def rec(offset):
    return bytes((offset & 0xFF, offset >> 8 & 0xFF, offset >> 16))


s = Session(["halt."])
s.run()
PROLOG = rec(s.file_offset("prolog.fnt"))
GORDON = rec(s.file_offset("gordon.fnt"))
check("prolog.fnt and gordon.fnt are two different records", PROLOG != GORDON,
      (PROLOG.hex(), GORDON.hex()))
check("the record at the first prompt is prolog.fnt's", s.font_at_prompts[:1] == [PROLOG],
      [b.hex() for b in s.font_at_prompts])
check("exit restores the record the session found", s.font_record() == GORDON,
      s.font_record().hex())
check("no font file is written: only prolog.db, the clauses' store",
      {w[1] for w in s.fs_writes} <= {to_screen("prolog.db")}, s.fs_writes[:3])


def meddle(session, n):
    if n == 0:                                    # right after the first prompt's assert
        session._wr3(session.font_rec, session.file_offset("gordon.fnt"))


s2 = Session(["one.", "halt."], on_read=meddle)
s2.run()
check("a setfont from another task between prompts is put back at the next prompt",
      s2.font_at_prompts == [PROLOG, PROLOG], [b.hex() for b in s2.font_at_prompts])
check("... and the exit still restores the session's own start record",
      s2.font_record() == GORDON, s2.font_record().hex())

s3 = Session(["halt."], font_record=None, files=None)
s3.mem[s3.font_rec:s3.font_rec + 3] = PROLOG     # what a killed session leaves
s3.run()
check("a session that starts on prolog.fnt already restores gordon.fnt",
      s3.font_at_prompts[:1] == [PROLOG] and s3.font_record() == GORDON,
      (s3.font_record().hex(), [b.hex() for b in s3.font_at_prompts]))

s4 = Session(["halt."], files={k: v for k, v in
                               (("gordon.fnt", bytes(2048)),) })
text = s4.run()
check("a missing prolog.fnt: a message, no switch, and the interpreter still runs",
      text.startswith("\nGordonProlog v1.0\n\n? no prolog.fnt") and s4.font_at_prompts[:1] == [GORDON]
      and "?- halt." in text and s4.exited, repr(text))

s5 = Session(["halt."], files={"gordon.fnt": bytes(2048), "prolog.fnt": bytes(1024)})
text5 = s5.run()
check("a prolog.fnt that is not a 2 KB font is refused the same way",
      "? no prolog.fnt" in text5 and s5.font_at_prompts[:1] == [GORDON],
      repr(text5))

# --- the font file the image ships -------------------------------------------
def glyph(data, code):
    return data[code * 8:code * 8 + 8]


with open(os.path.join(ROOT, "charsets", "gordon.fnt"), "rb") as fh:
    gordon = fh.read()
with open(os.path.join(ROOT, "charsets", "prolog.fnt"), "rb") as fh:
    prolog = fh.read()
check("prolog.fnt is 2 KB, like gordon.fnt", len(gordon) == 2048 and len(prolog) == 2048,
      (len(gordon), len(prolog)))
diff = sorted(set(i // 8 for i in range(2048) if gordon[i] != prolog[i]))
check("prolog.fnt differs from gordon.fnt at $60, $6A, $74, $A0 and $DE only",
      diff == [0x60, 0x6A, 0x74, 0xA0, 0xDE], diff)
check("gordon.fnt's $74, $6A and $DE repeat glyphs it also has at $65, $67 and $66",
      glyph(gordon, 0x74) == glyph(gordon, 0x65) and glyph(gordon, 0x6A) == glyph(gordon, 0x67)
      and glyph(gordon, 0xDE) == glyph(gordon, 0x66),
      (glyph(gordon, 0x74).hex(), glyph(gordon, 0x6A).hex(), glyph(gordon, 0xDE).hex()))
check("the at sign at $DE is gordon.fnt's '@' (its $00)", glyph(prolog, 0xDE) == glyph(gordon, 0),
      glyph(prolog, 0xDE).hex())
check("the left brace is at $74",
      glyph(prolog, 0x74) == bytes([0x0C, 0x10, 0x10, 0x20, 0x10, 0x10, 0x0C, 0]),
      glyph(prolog, 0x74).hex())
check("the right brace is at $6A",
      glyph(prolog, 0x6A) == bytes([0x30, 0x08, 0x08, 0x04, 0x08, 0x08, 0x30, 0]),
      glyph(prolog, 0x6A).hex())
check("gordon.fnt's $60 is blank and its $A0 the solid block",
      glyph(gordon, 0x60) == bytes(8) and glyph(gordon, 0xA0) == b"\xff" * 8,
      (glyph(gordon, 0x60).hex(), glyph(gordon, 0xA0).hex()))
check("the underscore is a bar one row above the bottom",
      glyph(prolog, 0x60) == bytes([0] * 6 + [0xFF, 0]), glyph(prolog, 0x60).hex())
mirror = bytes(int("{:08b}".format(b)[::-1], 2) for b in glyph(gordon, 0x2F))
check("the backslash is gordon.fnt's '/' mirrored left to right",
      glyph(prolog, 0xA0) == mirror, (glyph(prolog, 0xA0).hex(), mirror.hex()))
check("gordon.fnt itself is unchanged: the OS font stays the C64 hybrid",
      hashlib.sha1(gordon).hexdigest() == "e1d46a5445e694ffea5490b93bcf6348809a363a",
      hashlib.sha1(gordon).hexdigest())

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
