#!/usr/bin/env python3
"""gen-basic-msgs.py -- BASIC's printed text, out of its code and into the REU.

BASIC's code image is what decides how many pool pages it takes, and a character of
text costs a byte of it. Its messages -- the nineteen error messages, the prompts,
the sign-on and its own SAVE/LOAD replies -- are read only when they are printed, so
they live in one file in the REU filesystem (`basic.msg`), read a slot at a time.

One file, fixed SLOT-byte slots: a slot is longer than every message, so a message's
offset is `index * SLOT` and there is no offset table to read first. basic DMAs one
whole slot into its instance buffer and prints it from there.

Two encodings, by the name's prefix:
  B_*   ASCII bytes, as EhBASIC assembles its text (.encoding "ascii"), printed
        through lab_18c3; `\\r` and `\\n` in the text are the bytes $0D and $0A.
  BS_*  screen codes, as .text under .encoding "screencode_mixed" emits them,
        printed with kPrintString.

The error messages come first, in EhBASIC's error-code order: error code = 2 x index.

Output, from assets/ui/basic-msgs.txt:

    assets/ui/basic-msgs.bin             the slots, shipped as `basic.msg`
    src/tasks/dynamic/basic-msgs.inc     one B_* / BS_* index per message

Usage:
    python tools/gen-basic-msgs.py            write both files
    python tools/gen-basic-msgs.py -Check     exit 1 if either is not current
"""

import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "ui", "basic-msgs.txt")
BIN = os.path.join(ROOT, "assets", "ui", "basic-msgs.bin")
INC = os.path.join(ROOT, "src", "tasks", "dynamic", "basic-msgs.inc")

SLOT = 32                       # bytes per message slot: a message and its NUL

LINE = re.compile(r'^([A-Z][A-Z0-9_]*)\s+"(.*)"$')

# EhBASIC's error codes, in the order its lab_xerr expects: code = 2 x index.
ERRORS = ["NF", "SN", "RG", "OD", "FC", "OV", "OM", "US", "BS", "DD", "D0", "ID",
          "TM", "LS", "ST", "CN", "UF", "LD", "IQ"]


def write_if_changed(path, data):
    """Write `data` to `path` unless the file holds exactly that already."""
    try:
        with open(path, "rb") as fh:
            if fh.read() == data:
                return
    except OSError:
        pass
    with open(path, "wb") as fh:
        fh.write(data)


def screencode(text):
    """The bytes .text emits under screencode_mixed: a lower-case letter is $01-$1A,
    every other character in the mapped set is its own ASCII code."""
    return bytes((ord(c) - 96) if "a" <= c <= "z" else ord(c) for c in text)


assert screencode("aZ") == b"\x01\x5a", "screencode does not match screencode_mixed"


def screen_mapped(c):
    """The characters screencode() maps as screencode_mixed does."""
    return "a" <= c <= "z" or "A" <= c <= "Z" or 0x20 <= ord(c) <= 0x3F


def ascii_bytes(text):
    """EhBASIC's text under .encoding "ascii", with \\r and \\n as $0D and $0A."""
    out = bytearray()
    i = 0
    while i < len(text):
        c = text[i]
        if c == "\\":
            nxt = text[i + 1:i + 2]
            if nxt == "r":
                out.append(0x0D)
            elif nxt == "n":
                out.append(0x0A)
            else:
                raise ValueError("unknown escape \\%s" % nxt)
            i += 2
            continue
        if not 0x20 <= ord(c) <= 0x7E:
            raise ValueError("%r is not printable ASCII" % c)
        out.append(ord(c))
        i += 1
    return bytes(out)


def encode(name, text):
    if name.startswith("BS_"):
        odd = sorted({c for c in text if not screen_mapped(c)})
        if odd:
            raise ValueError("uses %s, which screencode() does not map the way "
                             "screencode_mixed does" % " ".join(repr(c) for c in odd))
        return screencode(text)
    if name.startswith("B_"):
        return ascii_bytes(text)
    raise ValueError("%s is neither a B_* nor a BS_* message name" % name)


def parse():
    """[(name, bytes)] in slot order. `//` comments and blank lines are skipped."""
    out = []
    seen = set()
    with open(SRC, encoding="ascii", newline="\n") as fh:
        for n, line in enumerate(fh, 1):
            s = line.strip()
            if not s or s.startswith("//"):
                continue
            m = LINE.match(s)
            if not m:
                raise SystemExit("%s:%d: not 'NAME \"text\"': %s" % (SRC, n, s))
            name, text = m.group(1), m.group(2)
            if name in seen:
                raise SystemExit("%s:%d: %s is declared twice" % (SRC, n, name))
            try:
                data = encode(name, text)
            except ValueError as exc:
                raise SystemExit("%s:%d: %s: %s" % (SRC, n, name, exc))
            if len(data) >= SLOT:
                raise SystemExit("%s:%d: %s is %d bytes, a slot holds %d"
                                 % (SRC, n, name, len(data), SLOT - 1))
            if 0 in data:
                raise SystemExit("%s:%d: %s has a NUL inside it" % (SRC, n, name))
            seen.add(name)
            out.append((name, data))
    names = [nm for nm, _ in out]
    want = ["B_ERR_" + e for e in ERRORS]
    if names[:len(want)] != want:
        raise SystemExit("%s: the first %d messages must be %s, in that order (error code = "
                         "2 x index)" % (SRC, len(want), ", ".join(want)))
    if len(out) > 255:
        raise SystemExit("%s: %d messages -- basic reads a slot index from one byte"
                         % (SRC, len(out)))
    return out


def build_blob(msgs):
    blob = bytearray()
    for _name, data in msgs:
        rec = data + b"\0"
        blob += rec + b"\0" * (SLOT - len(rec))
    return bytes(blob)


def build_inc(msgs):
    out = []
    out.append("// ==========================================")
    out.append("//  basic-msgs.inc -- GENERATED, do not edit by hand.")
    out.append("//  Source: assets/ui/basic-msgs.txt (tools/gen-basic-msgs.py)")
    out.append("// ==========================================")
    out.append("//  One index per string BASIC prints. The text is not here: the REU image")
    out.append("//  holds it as `basic.msg`, one B_MSG_SLOT-byte record per index, in this")
    out.append("//  order, each NUL terminated. B_* records are ASCII (lab_18c3), BS_* screen")
    out.append("//  codes (kPrintString). Error code = 2 x the index of its B_ERR_* message.")
    out.append(".const B_MSG_COUNT = %d" % len(msgs))
    out.append(".const B_MSG_SLOT = %d" % SLOT)
    for i, (name, _data) in enumerate(msgs):
        out.append(".const %-16s = %d" % (name, i))
    out.append("")
    return "\n".join(out)


def main():
    msgs = parse()
    blob = build_blob(msgs)
    inc = build_inc(msgs)

    if "-Check" in sys.argv:
        bad = False
        for path, want in ((INC, inc.encode("ascii")), (BIN, blob)):
            try:
                with open(path, "rb") as fh:
                    have = fh.read()
            except FileNotFoundError:
                print("gen-basic-msgs: %s is missing" % path)
                bad = True
                continue
            if have != want:
                print("gen-basic-msgs: %s is stale -- run the generator" % path)
                bad = True
        if bad:
            return 1
        print("gen-basic-msgs: OK (%d messages, %d bytes)" % (len(msgs), len(blob)))
        return 0

    # an unchanged file is not rewritten: the kernel's sources are watched (VS64's
    # autoBuild rebuilds build/ on a change, and the VICE labels with it)
    write_if_changed(INC, inc.encode("ascii"))
    write_if_changed(BIN, blob)
    print("gen-basic-msgs: wrote %d messages, %d bytes" % (len(msgs), len(blob)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
